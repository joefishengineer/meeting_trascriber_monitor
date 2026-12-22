# Convert.ps1 - turn .docx / .vtt / .srt / .txt into a standard transcript object and
# write the compact transcript .md defined by the Meeting Summary skill (v2.2).
# No AI. Keep this file ASCII-only (non-ASCII characters are built with [char]).

$script:MPMonths = 'January|February|March|April|May|June|July|August|September|October|November|December'
$script:MPDash = [string][char]0x2013          # en dash used in "[start-end]"
$script:MPMergeGapSec = 3                       # merge same-speaker caption cues closer than this

# ---------------------------------------------------------------- time helpers
function ConvertTo-MPTimeSpan([string]$Text) {
    $t = $Text.Trim()
    $ms = 0
    if ($t -match '^(.*)[\.,](\d{1,3})$') { $t = $Matches[1]; $ms = [int]($Matches[2].PadRight(3, '0')) }
    $parts = @($t.Split(':') | ForEach-Object { [int]$_ })
    if ($parts.Count -eq 3) { return New-Object TimeSpan(0, $parts[0], $parts[1], $parts[2], $ms) }
    if ($parts.Count -eq 2) { return New-Object TimeSpan(0, 0, $parts[0], $parts[1], $ms) }
    throw "Unreadable timestamp: $Text"
}

function Format-MPTime([TimeSpan]$T) {
    $s = [int][math]::Round($T.TotalSeconds)
    return '{0:00}:{1:00}:{2:00}' -f [int][math]::Floor($s / 3600), [int][math]::Floor(($s % 3600) / 60), ($s % 60)
}

function Format-MPDuration([double]$Seconds) {
    $s = [int][math]::Round($Seconds)
    $h = [int][math]::Floor($s / 3600); $m = [int][math]::Floor(($s % 3600) / 60); $r = $s % 60
    if ($h -gt 0) { return '{0}h {1:00}m' -f $h, $m }
    return '{0}m {1:00}s' -f $m, $r
}

# "47m 12s", "1h 2m 3s", "45m"  -> seconds, or $null
function ConvertFrom-MPDurationLine([string]$Text) {
    if ($Text -notmatch '^\s*(?:(\d+)h\s*)?(?:(\d+)m\s*)?(?:(\d+)s)?\s*$' -or -not $Text.Trim()) { return $null }
    $h = 0; $m = 0; $s = 0
    if ($Matches[1]) { $h = [int]$Matches[1] }
    if ($Matches[2]) { $m = [int]$Matches[2] }
    if ($Matches[3]) { $s = [int]$Matches[3] }
    return [double]($h * 3600 + $m * 60 + $s)
}

# ALL CAPS names -> Title Case (skill rule); mixed case left as-is
function ConvertTo-MPSpeakerName([string]$Name) {
    $n = ($Name -replace '\s+', ' ').Trim()
    if ($n -cmatch '[A-Z]' -and $n -cnotmatch '[a-z]') { $n = (Get-Culture).TextInfo.ToTitleCase($n.ToLower()) }
    return $n
}

# ---------------------------------------------------------------- titles and dates
function Get-MPCleanTitle([string]$Text) {
    if (-not $Text) { return '' }
    $t = $Text.Trim()
    $t = $t -replace '\.(docx|vtt|srt|txt)$', ''
    $t = $t -creplace '-[a-z]{2}-[A-Z]{2}$', ''                   # -en-US
    $t = $t -replace '[-_ ]+Meeting (Recording|Transcript)$', ''
    $t = $t -replace '[-_ ]*\d{8}_\d{6}(UTC)?', ''               # -20261202_155909UTC
    $t = $t -replace '[-_ ]+Transcript(ion)?$', ''
    $t = $t -replace '\s_\s', ' - '                              # Teams turns ":" into " _ "
    $t = $t -replace '_', ' '
    return ($t -replace '\s+', ' ').Trim(' ', '-')
}

function Test-MPGenericTitle([string]$Title) {
    return (-not $Title -or $Title.Length -lt 4 -or $Title -match '^(meeting|recording|transcript|untitled|new recording|call)(\s|\d|$)')
}

# lowercase-hyphenated subject for file names (skill 5c)
function ConvertTo-MPSlug([string]$Title) {
    $s = ($Title.ToLowerInvariant() -replace "['`]", '' -replace '[^a-z0-9]+', '-').Trim('-')
    if ($s.Length -gt 80) {
        $cut = $s.Substring(0, 81).LastIndexOf('-')          # cut at a word boundary
        if ($cut -lt 40) { $cut = 80 }
        $s = $s.Substring(0, $cut).Trim('-')
    }
    if (-not $s) { $s = 'meeting' }
    return $s
}

function Find-MPDate([string]$Text) {
    if (-not $Text) { return $null }
    try {
        $ci = [Globalization.CultureInfo]::GetCultureInfo('en-US')
        if ($Text -match "($script:MPMonths)\s+\d{1,2},?\s+\d{4}") {
            $d = [datetime]::MinValue
            if ([datetime]::TryParse(($Matches[0] -replace ',', ''), $ci, [Globalization.DateTimeStyles]::None, [ref]$d)) { return $d }
        }
        if ($Text -match '(\d{4})-(\d{2})-(\d{2})') { return New-Object DateTime([int]$Matches[1], [int]$Matches[2], [int]$Matches[3]) }
        if ($Text -match '(\d{4})(\d{2})(\d{2})_\d{6}') { return New-Object DateTime([int]$Matches[1], [int]$Matches[2], [int]$Matches[3]) }
        if ($Text -match '\b(\d{1,2})/(\d{1,2})/(\d{4})\b') { return New-Object DateTime([int]$Matches[3], [int]$Matches[1], [int]$Matches[2]) }
    } catch { }
    return $null
}

# True when a line is just a date/time, e.g. "December 2, 2026, 3:59PM"
function Test-MPDateLine([string]$Text) {
    if (-not (Find-MPDate $Text)) { return $false }
    $rest = $Text -replace "(?i)\b($script:MPMonths|monday|tuesday|wednesday|thursday|friday|saturday|sunday|am|pm|utc|gmt|at)\b", ''
    $rest = $rest -replace '(?i)\d+(am|pm)', '' -replace '[\d\s,:/\.\-]', ''
    return ($rest.Length -lt 2)
}

# Teams stamps like "20261202_155909UTC" -> local date/time
function Find-MPUtcStamp([string]$Text) {
    if ($Text -match '(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})UTC') {
        try {
            $u = New-Object DateTime([int]$Matches[1], [int]$Matches[2], [int]$Matches[3], [int]$Matches[4], [int]$Matches[5], [int]$Matches[6], [DateTimeKind]::Utc)
            return $u.ToLocalTime()
        } catch { }
    }
    return $null
}

# ---------------------------------------------------------------- .docx
function Get-MPDocxParagraphs([string]$Path) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $entry = $zip.GetEntry('word/document.xml')
        if (-not $entry) { throw 'This is not a valid Word document.' }
        $sr = New-Object IO.StreamReader($entry.Open(), [Text.Encoding]::UTF8)
        try { $xmlText = $sr.ReadToEnd() } finally { $sr.Close() }
    } finally { $zip.Dispose() }

    $xml = New-Object Xml.XmlDocument
    $xml.LoadXml($xmlText)
    $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
    $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($p in $xml.SelectNodes('//w:body//w:p', $ns)) {
        $sb = New-Object Text.StringBuilder
        foreach ($n in $p.SelectNodes('.//w:t | .//w:tab | .//w:br | .//w:cr', $ns)) {
            switch ($n.LocalName) {
                't'   { [void]$sb.Append($n.InnerText) }
                'tab' { [void]$sb.Append("`t") }
                default { [void]$sb.Append("`n") }
            }
        }
        $out.Add($sb.ToString())
    }
    return $out.ToArray()
}

# ---------------------------------------------------------------- line-based (docx text, .txt)
# Understands three layouts:
#   A) Teams .docx:   "Name   0:04"  then the text on following line(s)
#   B) inline:        "[00:00:04] Name: text"  or  "0:04 Name: text"
#   C) older Teams:   "0:0:4.120 --> 0:0:9.400"  then "Name"  then text
# Returns entries with a Start time only (End is filled in later).
function ConvertFrom-MPLines([string[]]$Lines) {
    $entries  = New-Object System.Collections.Generic.List[object]
    $preamble = New-Object System.Collections.Generic.List[string]
    $cur = $null
    $expectSpeaker = $false
    $reHeader = '^(?<name>[^\t:\[\]]{1,80}?)(?:\s{2,}|\t+)(?<ts>\d{1,2}:\d{2}(?::\d{2})?(?:\.\d+)?)\s*$'
    $reInline = '^\[?(?<ts>\d{1,2}:\d{2}(?::\d{2})?(?:\.\d+)?)(?:\s*[-' + $script:MPDash + ']\s*\d{1,2}:\d{2}(?::\d{2})?)?\]?\s*-?\s*(?<name>[^:\[\]]{1,60}?):\s+(?<text>.+)$'
    $reArrow  = '^(?<ts>\d{1,2}:\d{1,2}:\d{1,2}(?:[\.,]\d+)?)\s*-->\s*\S+'
    $reNoise  = '(started|stopped) transcription\s*$'

    foreach ($raw in $Lines) {
        if ($null -eq $raw) { continue }
        $line = $raw.Trim()
        if (-not $line -or $line -match $reNoise) { continue }

        if ($line -match $reArrow) {
            $cur = [pscustomobject]@{ Start = ConvertTo-MPTimeSpan $Matches['ts']; End = $null; Speaker = ''; Text = '' }
            $entries.Add($cur); $expectSpeaker = $true; continue
        }
        if ($line -match $reHeader) {
            $cur = [pscustomobject]@{ Start = ConvertTo-MPTimeSpan $Matches['ts']; End = $null; Speaker = (ConvertTo-MPSpeakerName $Matches['name']); Text = '' }
            $entries.Add($cur); $expectSpeaker = $false; continue
        }
        if ($line -match $reInline) {
            $cur = [pscustomobject]@{ Start = ConvertTo-MPTimeSpan $Matches['ts']; End = $null; Speaker = (ConvertTo-MPSpeakerName $Matches['name']); Text = $Matches['text'].Trim() }
            $entries.Add($cur); $expectSpeaker = $false; continue
        }
        if ($null -eq $cur) { $preamble.Add($line); continue }
        if ($expectSpeaker -and $line.Length -le 60 -and $line -notmatch '[\.\?!,]$') {
            $cur.Speaker = ConvertTo-MPSpeakerName $line; $expectSpeaker = $false; continue
        }
        $expectSpeaker = $false
        $cur.Text = (($cur.Text + ' ' + $line).Trim())
    }
    return [pscustomobject]@{
        Entries  = @($entries | Where-Object { $_.Text })
        Preamble = $preamble.ToArray()
    }
}

# Start-only entries -> turns with Start/End (end = next turn's start), merged by speaker.
function Complete-MPTurns($Entries, $DurationSec) {
    $list = @($Entries)
    $turns = New-Object System.Collections.Generic.List[object]
    foreach ($e in $list) {
        $last = $null
        if ($turns.Count -gt 0) { $last = $turns[$turns.Count - 1] }
        if ($last -and $e.Speaker -and $last.Speaker -eq $e.Speaker) { $last.Text = $last.Text + ' ' + $e.Text }
        else { $turns.Add([pscustomobject]@{ Start = $e.Start; End = $null; Speaker = $e.Speaker; Text = $e.Text }) }
    }
    for ($i = 0; $i -lt $turns.Count; $i++) {
        if ($i -lt $turns.Count - 1) { $turns[$i].End = $turns[$i + 1].Start }
        else {
            $endSec = $null
            if ($DurationSec -and $DurationSec -gt $turns[$i].Start.TotalSeconds) { $endSec = $DurationSec }
            else {
                $words = @($turns[$i].Text -split '\s+').Count   # rough speaking time for the last turn
                $endSec = $turns[$i].Start.TotalSeconds + [math]::Max(2, [math]::Round($words / 2.5))
            }
            $turns[$i].End = [TimeSpan]::FromSeconds($endSec)
        }
    }
    return $turns.ToArray()
}

# ---------------------------------------------------------------- .vtt / .srt
function ConvertFrom-MPCaptions([string]$Text) {
    $cues = New-Object System.Collections.Generic.List[object]
    foreach ($b in ($Text -split '(?:\r?\n){2,}')) {
        $ls = @($b -split '\r?\n' | Where-Object { $_.Trim() -ne '' })
        $i = -1
        for ($k = 0; $k -lt $ls.Count; $k++) { if ($ls[$k] -match '-->') { $i = $k; break } }
        if ($i -lt 0 -or $i -ge ($ls.Count - 1)) { continue }
        if ($ls[$i] -notmatch '^\s*(?<s>(\d{1,2}:)?\d{1,2}:\d{2}[\.,]\d{1,3})\s*-->\s*(?<e>(\d{1,2}:)?\d{1,2}:\d{2}[\.,]\d{1,3})') { continue }
        $start = ConvertTo-MPTimeSpan $Matches['s']
        $end = ConvertTo-MPTimeSpan $Matches['e']
        $body = ($ls[($i + 1)..($ls.Count - 1)] -join ' ')
        $speaker = ''
        if ($body -match '<v(?:\.[^\s>]+)?\s+(?<n>[^>]+)>') { $speaker = $Matches['n'].Trim() }
        $body = [System.Net.WebUtility]::HtmlDecode(($body -replace '<[^>]+>', '')).Trim()
        if (-not $speaker -and $body -match '^(?<n>[A-Za-z][^:]{0,60}):\s+(?<t>.+)$') { $speaker = $Matches['n'].Trim(); $body = $Matches['t'] }
        if (-not $body) { continue }
        if (-not $speaker) { $speaker = 'Unknown Speaker' }
        $cues.Add([pscustomobject]@{ Start = $start; End = $end; Speaker = (ConvertTo-MPSpeakerName $speaker); Text = ($body -replace '\s+', ' ') })
    }
    # merge consecutive cues by the same speaker when the gap is small (skill rule)
    $turns = New-Object System.Collections.Generic.List[object]
    foreach ($c in $cues) {
        $last = $null
        if ($turns.Count -gt 0) { $last = $turns[$turns.Count - 1] }
        if ($last -and $last.Speaker -eq $c.Speaker -and ($c.Start.TotalSeconds - $last.End.TotalSeconds) -le $script:MPMergeGapSec) {
            if ($c.End -gt $last.End) { $last.End = $c.End }
            $last.Text = $last.Text + ' ' + $c.Text
        } else {
            $turns.Add([pscustomobject]@{ Start = $c.Start; End = $c.End; Speaker = $c.Speaker; Text = $c.Text })
        }
    }
    return [pscustomobject]@{ Turns = $turns.ToArray(); Cues = $cues.ToArray() }
}

# talk time per speaker from timed items (cues for .vtt, turns otherwise)
function Get-MPTalkTime($TimedItems, $Turns) {
    $secs = [ordered]@{}
    foreach ($c in @($TimedItems)) {
        $d = [math]::Max(0, ($c.End - $c.Start).TotalSeconds)
        if ($secs.Contains($c.Speaker)) { $secs[$c.Speaker] += $d } else { $secs[$c.Speaker] = $d }
    }
    $total = 0.0; foreach ($v in $secs.Values) { $total += $v }
    if ($total -le 0) { $total = 1 }
    $rows = foreach ($k in $secs.Keys) {
        [pscustomobject]@{
            Speaker = $k; Seconds = $secs[$k]; Share = [math]::Round(100 * $secs[$k] / $total)
            Turns = @($Turns | Where-Object { $_.Speaker -eq $k }).Count
        }
    }
    return @($rows | Sort-Object Seconds -Descending)
}

# ---------------------------------------------------------------- entry point
function Get-MPTranscript([string]$Path) {
    $ext = [IO.Path]::GetExtension($Path).ToLowerInvariant()
    $preamble = @()
    $estimated = $true
    $durationSec = $null
    switch ($ext) {
        { $_ -eq '.vtt' -or $_ -eq '.srt' } {
            $c = ConvertFrom-MPCaptions (Get-Content -LiteralPath $Path -Raw -Encoding UTF8)
            $turns = @($c.Turns)
            $talk = Get-MPTalkTime $c.Cues $turns
            $estimated = $false
            if ($turns.Count -gt 0) { $durationSec = ($c.Cues | ForEach-Object { $_.End.TotalSeconds } | Measure-Object -Maximum).Maximum }
        }
        { $_ -eq '.docx' -or $_ -eq '.txt' } {
            if ($ext -eq '.docx') { $lines = foreach ($p in (Get-MPDocxParagraphs $Path)) { $p -split '\r?\n' } }
            else { $lines = Get-Content -LiteralPath $Path -Encoding UTF8 }
            $r = ConvertFrom-MPLines @($lines)
            $preamble = @($r.Preamble)
            foreach ($p in $preamble) { $d = ConvertFrom-MPDurationLine $p; if ($d) { $durationSec = $d; break } }
            $turns = @(Complete-MPTurns $r.Entries $durationSec)
            $talk = Get-MPTalkTime $turns $turns
        }
        default { throw "File type $ext is not supported." }
    }

    # Real Teams .docx header:  "<Title>-20261202_155909UTC-Meeting Recording" / "December 2, 2026, 3:59PM" (UTC)
    $title = ''
    $date = $null
    $stamp = $null
    foreach ($p in $preamble) {
        # our own transcript .md (renamed to .txt to reprocess it): "# Transcript: <title>", "- Date: 2026-12-16", "- Duration: 43m 18s"
        if ($p -match '^#\s*Transcript:\s*(.+)$') { if (-not $title) { $title = $Matches[1].Trim() }; continue }
        if ($p -match '^-\s*Date:\s*(\d{4}-\d{2}-\d{2})') { if (-not $date) { $date = Find-MPDate $Matches[1] }; continue }
        if ($p -match '^-\s*Duration:\s*(.+)$') { $d = ConvertFrom-MPDurationLine $Matches[1]; if ($d -and -not $durationSec) { $durationSec = $d }; continue }
        if ($p -match '^(#|>|\||-\s)') { continue }
        if (-not $stamp) { $stamp = Find-MPUtcStamp $p }
        if (Test-MPDateLine $p) { if (-not $date) { $date = Find-MPDate $p }; continue }
        if ($null -ne (ConvertFrom-MPDurationLine $p)) { continue }
        if (-not $title -and $p.Length -le 200) {
            $title = $p
            if (-not $date) { $date = Find-MPDate $p }
        }
    }
    if ($stamp) { $date = $stamp.Date }   # the UTC stamp, converted to local time, is the most reliable date

    return [pscustomobject]@{
        HeaderTitle = $title; HeaderDate = $date; Entries = @($turns); Talk = @($talk)
        DurationSec = $durationSec; EstimatedTimes = $estimated
        Speakers = @($talk | ForEach-Object { $_.Speaker })
    }
}

# ---------------------------------------------------------------- transcript .md (skill format)
function Format-MPTranscriptMarkdown($Meeting) {
    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine("# Transcript: $($Meeting.Title)")
    [void]$sb.AppendLine('')
    if ($Meeting.Flagged) {
        [void]$sb.AppendLine('> **FLAGGED: possible CUI/ITAR content.** Saved to the Restricted folder. Handle under Re:Build export-control rules.')
        [void]$sb.AppendLine('')
    }
    $dur = '[Not recorded]'
    if ($Meeting.DurationSec) { $dur = Format-MPDuration $Meeting.DurationSec }
    $ts = 'start' + $script:MPDash + 'end per turn (HH:MM:SS from start of recording)'
    if ($Meeting.EstimatedTimes) { $ts = "start per turn; end = next turn's start (talk time estimated)" }
    [void]$sb.AppendLine("- Date: $($Meeting.Date.ToString('yyyy-MM-dd'))")
    [void]$sb.AppendLine("- Duration: $dur")
    [void]$sb.AppendLine("- Source: $($Meeting.SourceName)")
    [void]$sb.AppendLine("- Speakers: $((@($Meeting.Speakers)) -join ', ')")
    [void]$sb.AppendLine("- Timestamps: $ts")
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## Talk time')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('| Speaker | Talk time | Share | Turns |')
    [void]$sb.AppendLine('|---|---|---|---|')
    foreach ($r in $Meeting.Talk) { [void]$sb.AppendLine(('| {0} | {1} | {2}% | {3} |' -f $r.Speaker, (Format-MPDuration $r.Seconds), $r.Share, $r.Turns)) }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## Transcript')
    [void]$sb.AppendLine('')
    foreach ($e in $Meeting.Entries) {
        $who = 'Unknown Speaker'
        if ($e.Speaker) { $who = $e.Speaker }
        [void]$sb.AppendLine(('[{0}{1}{2}] {3}: {4}' -f (Format-MPTime $e.Start), $script:MPDash, (Format-MPTime $e.End), $who, $e.Text))
    }
    return $sb.ToString()
}
