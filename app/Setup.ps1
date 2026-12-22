<#
.SYNOPSIS
  One-time setup for a new user: unblocks the files, creates Start-menu and desktop shortcuts,
  and opens the Automated Meeting Transcriber app. Run it with Setup.cmd (double-click). No admin rights needed.
  Re:Build Automated Meeting Transcriber rev 1.3 (2026-12-16). Point of contact: the repository owner.
#>
$ErrorActionPreference = 'Stop'
$app = Join-Path $PSScriptRoot 'MeetingProcessor-App.ps1'

if (-not $env:OneDriveCommercial -or -not (Test-Path -LiteralPath $env:OneDriveCommercial)) {
    Add-Type -AssemblyName PresentationFramework
    [void][System.Windows.MessageBox]::Show('Your Re:Build OneDrive was not found on this PC. Sign in to OneDrive for Re:Build, wait for it to sync, then run Setup again.', 'Automated Meeting Transcriber setup', 'OK', 'Warning')
    exit 1
}

# files copied from email, Teams or a download are marked as "from the internet"; clear that so they can run
Get-ChildItem -LiteralPath $PSScriptRoot -Recurse -File | Unblock-File -ErrorAction SilentlyContinue

$shell = New-Object -ComObject WScript.Shell
$targets = @(
    (Join-Path ([Environment]::GetFolderPath('Programs')) 'Automated Meeting Transcriber.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Automated Meeting Transcriber.lnk')
)
foreach ($lnk in $targets) {
    $s = $shell.CreateShortcut($lnk)
    $s.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $s.Arguments = "-NoProfile -STA -WindowStyle Hidden -File `"$app`""
    $s.WorkingDirectory = $PSScriptRoot
    $s.WindowStyle = 7   # minimized, so no console flashes up
    $s.Description = 'Re:Build Automated Meeting Transcriber'
    $s.Save()
}

# earlier revisions named the shortcuts 'Meeting Processor'; remove those so there is only one of each
foreach ($old in @((Join-Path ([Environment]::GetFolderPath('Programs')) 'Meeting Processor.lnk'), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Meeting Processor.lnk'))) {
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
}

Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') `
    -ArgumentList @('-NoProfile', '-STA', '-WindowStyle', 'Hidden', '-File', "`"$app`"") -WindowStyle Hidden
