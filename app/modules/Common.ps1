# Common.ps1 - settings, folder rules, logging, notifications and run state.
# Windows PowerShell 5.1. Keep this file ASCII-only.
#
# Re:Build Automated Meeting Transcriber - revision and point of contact (shown in the app, logs, summaries, guide)
$script:MPVersion = '1.3'
$script:MPReleaseDate = '2026-12-16'
$script:MPContact = 'the repository owner'

$script:MPAppRoot   = Split-Path -Parent $PSScriptRoot
$script:MPLogFolder = Join-Path $script:MPAppRoot 'logs'
$script:MPStatePath = Join-Path $script:MPAppRoot 'queue\state.json'
$script:MPKeyPath   = Join-Path $env:APPDATA 'ReBuild\MeetingProcessor\reva.key'
$script:MPNotify    = $true

# Only these ReVA models may be used. The web-search model (no ITAR/CUI) and the
# knowledge-base assistants are deliberately excluded.
$script:MPAllowedModels = @(
    'us-gov.anthropic.claude-sonnet-5-5',
    'us-gov.anthropic.claude-opus-5-5',
    'us-gov.anthropic.claude-sonnet-5',
    'us-gov.anthropic.claude-opus-4-8',
    'no-full-context-search'
)

$script:MPDefaultInstructions = @'
Write a concise meeting summary in Markdown with these sections:
## Overview (2-3 sentences)
## Key Discussion Points (bullets)
## Decisions (bullets; write "None recorded" if none)
## Action Items (table: Owner | Action | Due; write "None recorded" if none)
## Open Questions (bullets; omit the section if none)
Use only information stated in the transcript. Do not invent owners or dates.
'@

$script:MPSupportedExt = @('.docx', '.vtt', '.srt', '.txt')   # also the preference order for duplicates
$script:MPDuplicateWindowHours = 12
$script:MPMediaExt     = @('.mp4', '.m4a', '.mp3', '.wav', '.webm', '.mov', '.wma', '.aac')

# ---------------------------------------------------------------- small helpers
function Get-MPProp($Obj, [string]$Name, $Default) {
    if ($null -ne $Obj -and $Obj.PSObject.Properties[$Name] -and $null -ne $Obj.$Name) { return $Obj.$Name }
    return $Default
}

function Get-MPMeetingType($Value) {
    $v = ([string]$Value).Trim()
    if (-not $v -or $v -ieq 'General') { return 'General' }
    if ($v -ieq 'Interview') { return 'Interview' }
    return ''
}

function Expand-MPPath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $p = [Environment]::ExpandEnvironmentVariables($Path.Trim())
    if ($p -match '%') { return $p }   # unexpanded variable; caught by validation
    return [IO.Path]::GetFullPath($p).TrimEnd('\')
}

function Test-MPUnderRoot([string]$Path, [string]$Root) {
    if (-not $Path -or -not $Root) { return $false }
    $p = $Path.TrimEnd('\') + '\'
    $r = $Root.TrimEnd('\') + '\'
    return $p.StartsWith($r, [StringComparison]::OrdinalIgnoreCase)
}

function Write-MPUtf8([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}

function ConvertTo-MPSafeName([string]$Text) {
    $bad = [IO.Path]::GetInvalidFileNameChars()
    $sb = New-Object Text.StringBuilder
    foreach ($ch in $Text.ToCharArray()) {
        if ($bad -contains $ch) { [void]$sb.Append('-') } else { [void]$sb.Append($ch) }
    }
    $s = ($sb.ToString() -replace '\s+', ' ').Trim(' ', '.', '-')
    if ($s.Length -gt 90) { $s = $s.Substring(0, 90).Trim() }
    if (-not $s) { $s = 'Meeting' }
    return $s
}

function Get-MPUniquePath([string]$Folder, [string]$FileName) {
    $p = Join-Path $Folder $FileName
    if (-not (Test-Path -LiteralPath $p)) { return $p }
    $b = [IO.Path]::GetFileNameWithoutExtension($FileName)
    $x = [IO.Path]::GetExtension($FileName)
    for ($i = 2; $i -lt 1000; $i++) {
        $p = Join-Path $Folder ('{0} ({1}){2}' -f $b, $i, $x)
        if (-not (Test-Path -LiteralPath $p)) { return $p }
    }
    throw "Could not find a free file name in $Folder"
}

# ---------------------------------------------------------------- settings
function Get-MPConfig([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Settings file not found: $Path. Copy config\config.example.json to config\config.json and set your folders."
    }
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $errors = New-Object System.Collections.Generic.List[string]

    $rootSetting = [string](Get-MPProp $raw 'allowedRoot' '%OneDriveCommercial%')
    $root = Expand-MPPath $rootSetting
    if (-not $root -or $root -match '%' -or -not (Test-Path -LiteralPath $root)) {
        throw "The Re:Build OneDrive folder was not found ($rootSetting). OneDrive for Re:Build must be signed in and syncing on this PC."
    }

    $check = {
        param([string]$Label, [string]$Folder, [bool]$Required)
        if (-not $Folder) { if ($Required) { $errors.Add("$Label is not set.") }; return }
        if ($Folder -match '%') { $errors.Add("$Label uses an unknown variable: $Folder"); return }
        if (-not (Test-MPUnderRoot $Folder $root)) { $errors.Add("$Label is outside the Re:Build OneDrive and is not allowed: $Folder") }
    }

    $watch = @(@(Get-MPProp $raw 'watchFolders' @()) | ForEach-Object { Expand-MPPath ([string]$_) } | Where-Object { $_ })
    if ($watch.Count -eq 0) { $errors.Add('At least one watch folder is required.') }
    foreach ($w in $watch) { & $check 'Watch folder' $w $true }

    $defT = Expand-MPPath ([string](Get-MPProp $raw 'defaultTranscriptFolder' ''))
    $defS = Expand-MPPath ([string](Get-MPProp $raw 'defaultSummaryFolder' ''))
    $restricted = Expand-MPPath ([string](Get-MPProp $raw 'restrictedFolder' ''))
    $failed = Expand-MPPath ([string](Get-MPProp $raw 'failedFolder' ''))
    & $check 'Default transcript folder' $defT $true
    & $check 'Default summary folder' $defS $true
    & $check 'Restricted folder' $restricted $true
    & $check 'Failed folder' $failed $false

    # instructions = custom sections / extra guidance added to the Meeting Summary skill sections
    $defInstr = [string](Get-MPProp $raw 'defaultInstructions' '')
    $defType = Get-MPMeetingType (Get-MPProp $raw 'defaultMeetingType' 'General')
    if (-not $defType) { $errors.Add("defaultMeetingType must be General or Interview."); $defType = 'General' }

    $revaRaw = Get-MPProp $raw 'reva' $null
    $reva = [pscustomobject]@{
        BaseUrl           = ([string](Get-MPProp $revaRaw 'baseUrl' 'https://reva.app.rebuildmanufacturing.us')).TrimEnd('/')
        Model             = [string](Get-MPProp $revaRaw 'model' 'us-gov.anthropic.claude-sonnet-5-5')
        Mode              = [string](Get-MPProp $revaRaw 'mode' 'Live')
        TimeoutSec        = [int](Get-MPProp $revaRaw 'timeoutSec' 300)
        Retries           = [math]::Max(1, [int](Get-MPProp $revaRaw 'retries' 3))
        RetryDelaySec     = [int](Get-MPProp $revaRaw 'retryDelaySec' 20)
        QueueRetryMinutes = [math]::Max(1, [int](Get-MPProp $revaRaw 'queueRetryMinutes' 15))
    }
    if ($script:MPAllowedModels -notcontains $reva.Model) { $errors.Add("ReVA model '$($reva.Model)' is not on the allowed list.") }
    if (@('Live', 'Mock') -notcontains $reva.Mode) { $errors.Add("ReVA mode must be Live or Mock (found '$($reva.Mode)').") }

    $defaultRule = [pscustomobject]@{
        Name = 'Default'; Match = @(); TranscriptFolder = $defT; SummaryFolder = $defS
        AiAllowed = [bool](Get-MPProp $raw 'defaultAiAllowed' $true); Instructions = $defInstr; Model = $reva.Model
        MeetingType = $defType
    }

    $rules = @()
    foreach ($r in @(Get-MPProp $raw 'rules' @())) {
        $name = [string](Get-MPProp $r 'name' 'Unnamed rule')
        $match = @(@(Get-MPProp $r 'match' @()) | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
        if ($match.Count -eq 0) { $errors.Add("Rule '$name' has no title keywords."); continue }
        $tf = Expand-MPPath ([string](Get-MPProp $r 'transcriptFolder' '')); if (-not $tf) { $tf = $defT }
        $sf = Expand-MPPath ([string](Get-MPProp $r 'summaryFolder' ''));    if (-not $sf) { $sf = $defS }
        & $check "Rule '$name' transcript folder" $tf $true
        & $check "Rule '$name' summary folder" $sf $true
        $instr = [string](Get-MPProp $r 'instructions' ''); if (-not $instr.Trim()) { $instr = $defInstr }
        $mtype = Get-MPMeetingType (Get-MPProp $r 'meetingType' $defType)
        if (-not $mtype) { $errors.Add("Rule '$name' meetingType must be General or Interview."); $mtype = 'General' }
        $model = [string](Get-MPProp $r 'model' $reva.Model)
        if ($script:MPAllowedModels -notcontains $model) { $errors.Add("Rule '$name' uses model '$model', which is not allowed.") }
        $rules += [pscustomobject]@{
            Name = $name; Match = $match; TranscriptFolder = $tf; SummaryFolder = $sf
            AiAllowed = [bool](Get-MPProp $r 'aiAllowed' $true); Instructions = $instr; Model = $model
            MeetingType = $mtype
        }
    }

    if ($errors.Count -gt 0) { throw ("Settings problems:`n - " + ($errors -join "`n - ")) }

    # create folders that don't exist yet (all are inside the Re:Build OneDrive)
    $all = @($watch) + @($defT, $defS, $restricted, $failed) + @($rules | ForEach-Object { $_.TranscriptFolder; $_.SummaryFolder })
    foreach ($f in ($all | Where-Object { $_ } | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $f)) { New-Item -ItemType Directory -Force -Path $f | Out-Null }
    }
    $script:MPNotify = [bool](Get-MPProp $raw 'notifications' $true)

    # optional: keep logs and run state somewhere else (used by the test script)
    $dataFolder = Expand-MPPath ([string](Get-MPProp $raw 'dataFolder' ''))
    if ($dataFolder) {
        $script:MPLogFolder = Join-Path $dataFolder 'logs'
        $script:MPStatePath = Join-Path $dataFolder 'queue\state.json'
    }
    foreach ($f in @($script:MPLogFolder, (Split-Path -Parent $script:MPStatePath))) {
        if (-not (Test-Path -LiteralPath $f)) { New-Item -ItemType Directory -Force -Path $f | Out-Null }
    }

    return [pscustomobject]@{
        AllowedRoot      = $root
        WatchFolders     = $watch
        RestrictedFolder = $restricted
        FailedFolder     = $failed
        DefaultRule      = $defaultRule
        Rules            = $rules
        ReVA             = $reva
        PollSeconds      = [math]::Max(5, [int](Get-MPProp $raw 'pollSeconds' 15))
        MinEntries       = [int](Get-MPProp $raw 'minEntries' 3)
        MinChars         = [int](Get-MPProp $raw 'minChars' 200)
        KeywordsPath     = Join-Path $script:MPAppRoot 'config\cui-itar-keywords.json'
    }
}

# ---------------------------------------------------------------- logging
function Write-MPEngineLog([string]$Message, [string]$Level = 'INFO') {
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    try {
        if (-not (Test-Path -LiteralPath $script:MPLogFolder)) { New-Item -ItemType Directory -Force -Path $script:MPLogFolder | Out-Null }
        Add-Content -LiteralPath (Join-Path $script:MPLogFolder 'engine.log') -Value $line -Encoding UTF8
    } catch { }
    Write-Host $line
}

# Master activity log: metadata only, never meeting text.
function Write-MPActivity([hashtable]$Data) {
    $cols = 'Timestamp', 'SourceFile', 'Outcome', 'Stage', 'Reason', 'MeetingTitle', 'MeetingDate', 'Rule',
            'AIUsed', 'Model', 'Flagged', 'FlagSources', 'FlagCategories', 'Mentions', 'TranscriptPath', 'SummaryPath', 'Seconds'
    $o = [ordered]@{}
    foreach ($c in $cols) { $o[$c] = if ($Data.ContainsKey($c)) { [string]$Data[$c] } else { '' } }
    $o['Timestamp'] = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $path = Join-Path $script:MPLogFolder 'activity-log.csv'
    # if the columns changed in an update, start a new log and keep the old one
    if (Test-Path -LiteralPath $path) {
        $header = Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8
        if ($header -notmatch '"Mentions"') {
            Rename-Item -LiteralPath $path -NewName ('activity-log-before-{0}.csv' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
        }
    }
    [pscustomobject]$o | Export-Csv -LiteralPath $path -Append -NoTypeInformation -Encoding UTF8
}

function Show-MPNotification([string]$Title, [string]$Message) {
    if (-not $script:MPNotify) { return }
    try {
        [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
        $t = [Security.SecurityElement]::Escape($Title)
        $m = [Security.SecurityElement]::Escape($Message)
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$t</text><text>$m</text></binding></visual></toast>")
        $appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        $toast = New-Object Windows.UI.Notifications.ToastNotification $xml
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show($toast)
    } catch {
        Write-MPEngineLog "Notification could not be shown: $($_.Exception.Message)" 'WARN'
    }
}

# ---------------------------------------------------------------- run state (skips and ReVA queue)
function Get-MPFileKey($File) { return '{0}|{1}|{2}' -f $File.FullName, $File.Length, $File.LastWriteTimeUtc.Ticks }

function Get-MPState {
    $s = @{ skipped = @{}; pending = @{}; processed = @{} }
    if (Test-Path -LiteralPath $script:MPStatePath) {
        try {
            $j = Get-Content -LiteralPath $script:MPStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($j.skipped) { foreach ($p in $j.skipped.PSObject.Properties) { $s.skipped[$p.Name] = [string]$p.Value } }
            if ($j.pending) {
                foreach ($p in $j.pending.PSObject.Properties) {
                    $s.pending[$p.Name] = @{ attempts = [int]$p.Value.attempts; nextTry = [string]$p.Value.nextTry; notified = [bool]$p.Value.notified }
                }
            }
            if ($j.PSObject.Properties['processed'] -and $j.processed) {
                foreach ($p in $j.processed.PSObject.Properties) {
                    $s.processed[$p.Name] = @{ ext = [string]$p.Value.ext; at = [string]$p.Value.at; seconds = [double]$p.Value.seconds; title = [string]$p.Value.title }
                }
            }
        } catch { Write-MPEngineLog 'Run-state file was unreadable; starting fresh.' 'WARN' }
    }
    return $s
}

function Save-MPState($State) {
    $State | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:MPStatePath -Encoding UTF8
}

function Remove-MPStaleState($State) {
    foreach ($k in @($State.skipped.Keys)) { if (-not (Test-Path -LiteralPath ($k.Split('|')[0]))) { $State.skipped.Remove($k) } }
    foreach ($k in @($State.pending.Keys)) { if (-not (Test-Path -LiteralPath $k)) { $State.pending.Remove($k) } }
    $cutoff = (Get-Date).AddHours(-24)
    foreach ($k in @($State.processed.Keys)) {
        try { if ([datetime]::Parse($State.processed[$k].at) -lt $cutoff) { $State.processed.Remove($k) } } catch { $State.processed.Remove($k) }
    }
}

# Same meeting in another format? Key = folder + file name without extension.
function Get-MPMeetingKey($File) { return (Join-Path $File.DirectoryName $File.BaseName).ToLowerInvariant() }

function Get-MPFormatRank($File) {
    $i = [array]::IndexOf($script:MPSupportedExt, $File.Extension.ToLowerInvariant())
    if ($i -lt 0) { return 99 }
    return $i
}

function Test-MPIgnoredFile($File) {
    $n = $File.Name
    return ($n -like '~$*' -or $n -like '*.tmp' -or $n -like '*.partial' -or $n -like '*.crdownload' -or
            $n -like '.*' -or $n -ieq 'desktop.ini' -or $n -like '*.lnk' -or $n -like '*.md')
}

function Test-MPFileReady($File, [switch]$Wait) {
    if ($File.Length -eq 0) { return $false }
    $age = ((Get-Date) - $File.LastWriteTime).TotalSeconds
    if ($age -lt 5) {
        if (-not $Wait) { return $false }
        Start-Sleep -Seconds ([math]::Ceiling(5 - $age))
        $File.Refresh()
    }
    try { $s = [IO.File]::Open($File.FullName, 'Open', 'Read', 'None'); $s.Close(); return $true } catch { return $false }
}
