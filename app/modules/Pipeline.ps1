# Pipeline.ps1 - process one meeting file end to end.
# Rule: the original is deleted only after the saved files are confirmed. Any failure keeps it.
# Keep this file ASCII-only.

function Stop-MPFile($File, $Config, $State, [string]$Key, [hashtable]$Log, [string]$Reason, [string]$Outcome = 'Stopped') {
    $Log.Outcome = $Outcome
    $Log.Reason = $Reason
    $where = 'It was left where it is.'
    if ($Config.FailedFolder) {
        try {
            Move-Item -LiteralPath $File.FullName -Destination (Get-MPUniquePath $Config.FailedFolder $File.Name)
            $where = 'It was moved to the Failed folder.'
        } catch { $State.skipped[$Key] = $Reason }
    } else {
        $State.skipped[$Key] = $Reason   # don't retry until the file changes
    }
    $State.pending.Remove($File.FullName)
    Write-MPActivity $Log
    Write-MPEngineLog "STOPPED $($File.Name) at $($Log.Stage): $Reason" 'WARN'
    Show-MPNotification "Meeting file not processed: $($File.Name)" "$Reason $where"
    return $Outcome
}

function Add-MPToQueue($File, $Config, $State, [hashtable]$Log, [string]$Reason) {
    $p = $State.pending[$File.FullName]
    if (-not $p) { $p = @{ attempts = 0; nextTry = ''; notified = $false } }
    $p.attempts = [int]$p.attempts + 1
    $p.nextTry = (Get-Date).AddMinutes($Config.ReVA.QueueRetryMinutes).ToString('o')
    if (-not $p.notified) {
        Show-MPNotification "ReVA unavailable: $($File.Name)" "$Reason Will retry every $($Config.ReVA.QueueRetryMinutes) minutes. The original is safe."
        $p.notified = $true
    }
    $State.pending[$File.FullName] = $p
    $Log.Outcome = 'Queued'
    $Log.Reason = "$Reason (attempt $($p.attempts))"
    Write-MPActivity $Log
    Write-MPEngineLog "QUEUED $($File.Name): $Reason" 'WARN'
    return 'Queued'
}

function Invoke-MPFile($File, $Config, $State, [string]$Mode) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $key = Get-MPFileKey $File
    $log = @{ SourceFile = $File.Name; Stage = 'Convert'; AIUsed = 'No'; Flagged = 'No' }
    Write-MPEngineLog "Processing $($File.Name)"
    try {
        # 1. Convert -------------------------------------------------------
        $ext = $File.Extension.ToLowerInvariant()
        if ($script:MPMediaExt -contains $ext) {
            return Stop-MPFile $File $Config $State $key $log 'Video and audio files need Phase 3 (local transcription), which is not installed yet.'
        }
        if ($script:MPSupportedExt -notcontains $ext) {
            return Stop-MPFile $File $Config $State $key $log "File type '$ext' is not supported. Use .docx, .vtt, .srt or .txt."
        }
        $t = Get-MPTranscript $File.FullName

        # Word file with a matching .vtt next to it (same meeting downloaded twice)?
        # Keep the Word file's title and date, but use the .vtt's exact start-end times and talk time.
        $timingNote = ''
        if ($ext -eq '.docx') {
            $vtt = Join-Path $File.DirectoryName ($File.BaseName + '.vtt')
            if (Test-Path -LiteralPath $vtt) {
                try {
                    $tv = Get-MPTranscript $vtt
                    $lastDocx = @($t.Entries)[-1].Start.TotalSeconds
                    $lastVtt = @($tv.Entries)[-1].Start.TotalSeconds
                    if (@($tv.Entries).Count -gt 0 -and [math]::Abs($lastDocx - $lastVtt) -le 90) {
                        $t.Entries = $tv.Entries; $t.Talk = $tv.Talk; $t.DurationSec = $tv.DurationSec
                        $t.EstimatedTimes = $false; $t.Speakers = $tv.Speakers
                        $timingNote = 'timings from matching .vtt'
                    }
                } catch { Write-MPEngineLog "Matching .vtt could not be read; using Word timings. $($_.Exception.Message)" 'WARN' }
            }
        }

        # 2. Local check ---------------------------------------------------
        $log.Stage = 'Check'
        $v = Test-MPTranscript $t $Config
        if (-not $v.Ok) { return Stop-MPFile $File $Config $State $key $log $v.Reason }

        $title = Get-MPCleanTitle $t.HeaderTitle
        if (Test-MPGenericTitle $title) { $title = Get-MPCleanTitle $File.BaseName }
        $date = $t.HeaderDate
        if (-not $date) { $date = Find-MPDate $File.Name }
        if (-not $date) { $date = $File.LastWriteTime }

        # Same meeting already processed from another format (e.g. .docx and .vtt downloads)?
        $meetingKey = Get-MPMeetingKey $File
        $lengthSec = [math]::Round(@($t.Entries)[-1].Start.TotalSeconds)
        $prev = $State.processed[$meetingKey]
        if ($prev -and $prev.ext -ne $ext -and
            [datetime]::Parse($prev.at) -gt (Get-Date).AddHours(-$script:MPDuplicateWindowHours) -and
            [math]::Abs([double]$prev.seconds - $lengthSec) -le 90) {
            $log.Stage = 'Duplicate'
            $log.Outcome = 'Duplicate'
            $log.MeetingTitle = $prev.title
            $log.Reason = "Same meeting was already processed from the $($prev.ext) file; this extra copy was deleted."
            Remove-Item -LiteralPath $File.FullName -Force
            $State.pending.Remove($File.FullName)
            Write-MPActivity $log
            Write-MPEngineLog "DUPLICATE $($File.Name): already processed from $($prev.ext); deleted."
            return 'Duplicate'
        }

        # 3. Route ---------------------------------------------------------
        $log.Stage = 'Route'
        $rule = Select-MPRule $title $File.Name $Config
        $log.Rule = $rule.Name

        $sourceName = $File.Name
        if ($timingNote) { $sourceName = "$($File.Name) ($timingNote)" }
        $meeting = [pscustomobject]@{
            Title = $title; Date = $date; SourceName = $sourceName; Entries = @($t.Entries)
            Talk = @($t.Talk); Speakers = @($t.Speakers); DurationSec = $t.DurationSec; EstimatedTimes = $t.EstimatedTimes
            Flagged = $false; FlagCategories = @(); Mentions = @()
        }

        # 4. Local CUI/ITAR scan -------------------------------------------
        $log.Stage = 'Scan'
        $plain = $title + "`n" + ((@($t.Entries) | ForEach-Object { $_.Speaker + ': ' + $_.Text }) -join "`n")
        $scan = Find-MPSensitiveMarkings $plain $Config
        $markings = @($scan.Markings)
        $mentions = @($scan.Mentions)

        # 5. ReVA (only if the rule allows AI) -----------------------------
        $ai = $null
        $modelLabel = ''
        if ($rule.AiAllowed) {
            $log.Stage = 'ReVA'
            $log.AIUsed = 'Yes'
            $modelLabel = $rule.Model
            if ($Mode -eq 'Mock') { $modelLabel = 'MOCK test mode' }
            $log.Model = $modelLabel
            try {
                $ai = Invoke-MPReVAAnalysis -Config $Config -Mode $Mode -TranscriptMarkdown (Format-MPTranscriptMarkdown $meeting) `
                      -Instructions $rule.Instructions -Title $title -Model $rule.Model -MeetingType $rule.MeetingType
            } catch {
                return Add-MPToQueue $File $Config $State $log $_.Exception.Message
            }
            if (-not $ai.is_meeting_transcript) {
                return Stop-MPFile $File $Config $State $key $log "ReVA says this is not a meeting transcript: $($ai.reason)"
            }
            if ((Test-MPGenericTitle $title) -and $ai.title) { $title = Get-MPCleanTitle ([string]$ai.title); $meeting.Title = $title }
        }
        $log.MeetingTitle = $title
        $log.MeetingDate = $date.ToString('yyyy-MM-dd')

        # 6. Flag decision -------------------------------------------------
        # Restricted if: a real marking is found, OR ReVA judges controlled content is present,
        # OR the topic is mentioned in a meeting whose rule does not allow AI (no ReVA second opinion).
        $sources = @()
        $details = @()
        if ($markings.Count -gt 0) { $sources += 'Keyword scan'; $details += ('keyword scan: ' + ($markings -join ', ')) }
        if (-not $rule.AiAllowed -and $mentions.Count -gt 0) {
            $sources += 'Keyword mention (no AI check)'
            $details += ('mentioned, and AI is not allowed for this rule: ' + ($mentions -join ', '))
        }
        if ($ai -and $ai.sensitive_flag) {
            $sources += 'ReVA'
            $aiCats = @(@($ai.sensitive_categories) | Where-Object { $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique)
            if ($aiCats.Count -eq 0) { $aiCats = @('flagged') }
            $details += ('ReVA: ' + ($aiCats -join ', '))
        }
        $meeting.Flagged = ($sources.Count -gt 0)
        $meeting.FlagCategories = @($details -join '; ')
        $meeting.Mentions = $mentions
        $log.Mentions = ($mentions -join ', ')
        if ($meeting.Flagged) {
            $log.Flagged = 'Yes'; $log.FlagSources = ($sources -join ', '); $log.FlagCategories = ($details -join '; ')
        }

        # 7. Save ----------------------------------------------------------
        $log.Stage = 'Save'
        $tFolder = $rule.TranscriptFolder
        $sFolder = $rule.SummaryFolder
        if ($meeting.Flagged) { $tFolder = $Config.RestrictedFolder; $sFolder = $Config.RestrictedFolder }
        # skill naming: <subject>-<YYYYMMDD>-transcript.md / -summary.html
        $base = '{0}-{1}' -f (ConvertTo-MPSlug $title), $date.ToString('yyyyMMdd')

        $tPath = Get-MPUniquePath $tFolder "$base-transcript.md"
        Write-MPUtf8 $tPath (Format-MPTranscriptMarkdown $meeting)
        $sPath = ''
        if ($ai) {
            $sPath = Get-MPUniquePath $sFolder "$base-summary.html"
            Write-MPUtf8 $sPath (Format-MPSummaryHtml $meeting $ai $rule.Name $modelLabel $rule.MeetingType (Split-Path -Leaf $tPath))
        }
        foreach ($p in @($tPath, $sPath) | Where-Object { $_ }) {
            if (-not (Test-Path -LiteralPath $p) -or (Get-Item -LiteralPath $p).Length -eq 0) { throw "A saved file could not be confirmed: $p" }
        }
        $log.TranscriptPath = $tPath
        $log.SummaryPath = $sPath

        # 8. Finish --------------------------------------------------------
        $log.Stage = 'Finish'
        $log.Outcome = 'Processed'
        try { Remove-Item -LiteralPath $File.FullName -Force }
        catch {
            $State.skipped[$key] = 'Processed, but the original could not be deleted.'
            $log.Reason = 'Saved, but the original could not be deleted (in use?). Delete it manually.'
        }
        $State.pending.Remove($File.FullName)
        $State.processed[$meetingKey] = @{ ext = $ext; at = (Get-Date).ToString('o'); seconds = $lengthSec; title = $title }
        $log.Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1)
        Write-MPActivity $log
        $dest = Split-Path -Leaf $tFolder
        if ($meeting.Flagged) { $dest = 'the Restricted folder (CUI/ITAR flag)' }
        Write-MPEngineLog "DONE $($File.Name) -> $tPath"
        Show-MPNotification "Meeting processed: $title" "Saved to $dest."
        return 'Processed'
    } catch {
        $log.Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1)
        return Stop-MPFile $File $Config $State $key $log ("Unexpected error: " + $_.Exception.Message) 'Error'
    }
}
