<#
.SYNOPSIS
  Re:Build Automated Meeting Transcriber - background engine. Rev 1.3 (2026-12-16).
  Point of contact: the repository owner.

.DESCRIPTION
  Watches the folders in config\config.json. Each meeting file is converted to a
  time-stamped transcript, checked, routed by meeting title, scanned for CUI/ITAR
  markings, summarized by ReVA (if the rule allows AI), saved, and logged.
  The original is deleted only after the saved files are confirmed.

.EXAMPLE
  .\Start-MeetingProcessor.ps1                  # run continuously
.EXAMPLE
  .\Start-MeetingProcessor.ps1 -Once -ReVAMode Mock   # process what is there now, without calling ReVA
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = '',
    [switch]$Once,
    [ValidateSet('', 'Live', 'Mock')][string]$ReVAMode = ''
)

$ErrorActionPreference = 'Stop'
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot 'config\config.json' }
foreach ($m in 'Common', 'Convert', 'Validate', 'Route', 'CuiScan', 'ReVA', 'Render', 'Pipeline') {
    . (Join-Path $PSScriptRoot "modules\$m.ps1")
}

# one copy per settings file (so a test run doesn't collide with the real monitor)
$created = $false
$cfgFull = [IO.Path]::GetFullPath($ConfigPath).ToLowerInvariant()
$sha = [Security.Cryptography.SHA1]::Create()
$hash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($cfgFull))) -replace '-', '').Substring(0, 12)
$mutex = New-Object Threading.Mutex($true, "Local\ReBuildMeetingProcessor_$hash", [ref]$created)
if (-not $created) { Write-Host 'The Automated Meeting Transcriber is already running for these settings.'; exit 1 }

try {
    $config = Get-MPConfig $ConfigPath
    $mode = $config.ReVA.Mode
    if ($ReVAMode) { $mode = $ReVAMode }
    Write-MPEngineLog ("Started Automated Meeting Transcriber rev {0} (ReVA mode: {1}). Watching: {2}" -f $script:MPVersion, $mode, ($config.WatchFolders -join '; '))
    $state = Get-MPState

    do {
        foreach ($folder in $config.WatchFolders) {
            # same meeting in several formats: the preferred format (.docx first) is processed first
            $files = @(Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue |
                       Where-Object { -not (Test-MPIgnoredFile $_) } |
                       Sort-Object BaseName, @{ Expression = { Get-MPFormatRank $_ } })
            foreach ($f in $files) {
                if ($state.skipped.ContainsKey((Get-MPFileKey $f))) { continue }
                if ($state.pending.ContainsKey($f.FullName)) {
                    if ([datetime]::Parse($state.pending[$f.FullName].nextTry) -gt (Get-Date)) { continue }
                }
                if (-not (Test-MPFileReady $f -Wait:$Once)) { continue }
                [void](Invoke-MPFile -File $f -Config $config -State $state -Mode $mode)
                Save-MPState $state
            }
        }
        Remove-MPStaleState $state
        Save-MPState $state
        if (-not $Once) { Start-Sleep -Seconds $config.PollSeconds }
    } while (-not $Once)

    Write-MPEngineLog 'Finished.'
} catch {
    Write-MPEngineLog ('Engine stopped: ' + $_.Exception.Message) 'ERROR'
    Show-MPNotification 'Automated Meeting Transcriber stopped' $_.Exception.Message
    exit 2
} finally {
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
