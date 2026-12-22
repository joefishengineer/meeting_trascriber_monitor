<#
.SYNOPSIS
  Installer for the Re:Build Automated Meeting Transcriber. Run it with START HERE.cmd (double-click).
  Rev 1.3 (2026-12-16). Point of contact: the repository owner.

.DESCRIPTION
  Copies the program to %LOCALAPPDATA%\ReBuild\AutomatedMeetingTranscriber, adds Start-menu and
  desktop shortcuts, and opens the app, which walks a new user through the ReVA key and turning
  the monitor on. No admin rights needed. Safe to run again to update: the user's settings, logs
  and queue are never overwritten, and a running monitor is stopped and restarted.

.PARAMETER InstallDir
  Where to install (default: %LOCALAPPDATA%\ReBuild\AutomatedMeetingTranscriber).
.PARAMETER NoShortcuts
  Testing: do not create shortcuts.
.PARAMETER NoLaunch
  Testing: do not open the app.
.PARAMETER TestMode
  Testing: do not stop or restart any running monitor or scheduled task.
#>
param(
    [string]$InstallDir = '',
    [switch]$NoShortcuts,
    [switch]$NoLaunch,
    [switch]$TestMode
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
if (-not $InstallDir) { $InstallDir = Join-Path $env:LOCALAPPDATA 'ReBuild\AutomatedMeetingTranscriber' }
$src = $PSScriptRoot
$taskName = 'ReBuild Meeting Processor'
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

function Show-InstallMsg([string]$Text, [string]$Icon = 'Information') {
    [void][System.Windows.MessageBox]::Show($Text, 'Automated Meeting Transcriber setup', 'OK', $Icon)
}

try {
    if (-not $env:OneDriveCommercial -or -not (Test-Path -LiteralPath $env:OneDriveCommercial)) {
        Show-InstallMsg "Your Re:Build OneDrive was not found on this PC.`n`nSign in to OneDrive for Re:Build, wait for it to finish syncing, then double-click START HERE again." 'Warning'
        exit 1
    }

    # 1. stop anything already running (an earlier install being updated)
    $restartTask = $false
    if (-not $TestMode) {
        $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        if ($task) {
            Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
            if (([string]$task.Actions[0].Arguments).Contains($InstallDir)) { $restartTask = $true }
            else { Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue }   # an older install elsewhere: "Turn on" makes a fresh one
        }
        Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
            Where-Object { $_.CommandLine -like '*Start-MeetingProcessor.ps1*' -and $_.CommandLine -notlike '*-Once*' -and $_.ProcessId -ne $PID } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Start-Sleep -Seconds 2
    }

    # 2. copy the program (never overwrite the user's settings, logs or queue)
    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    $same = ([IO.Path]::GetFullPath($src).TrimEnd('\') -ieq [IO.Path]::GetFullPath($InstallDir).TrimEnd('\'))
    if (-not $same) {
        Get-ChildItem -LiteralPath $src -Recurse -File | ForEach-Object {
            $rel = $_.FullName.Substring($src.Length + 1)
            if ($rel -ieq 'config\config.json' -or $rel -like 'logs\*' -or $rel -like 'queue\*') { return }
            $dest = Join-Path $InstallDir $rel
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
            Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
        }
    }
    Get-ChildItem -LiteralPath $InstallDir -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
    $appScript = Join-Path $InstallDir 'MeetingProcessor-App.ps1'
    if (-not (Test-Path -LiteralPath $appScript)) { throw "The program files were not copied correctly ($appScript is missing)." }

    # 3. shortcuts (and remove the names used by earlier revisions)
    if (-not $NoShortcuts) {
        $shell = New-Object -ComObject WScript.Shell
        $dirs = @([Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop'))
        foreach ($d in $dirs) {
            $s = $shell.CreateShortcut((Join-Path $d 'Automated Meeting Transcriber.lnk'))
            $s.TargetPath = $psExe
            $s.Arguments = "-NoProfile -STA -WindowStyle Hidden -File `"$appScript`""
            $s.WorkingDirectory = $InstallDir
            $s.WindowStyle = 7
            $s.Description = 'Re:Build Automated Meeting Transcriber'
            $s.Save()
            $old = Join-Path $d 'Meeting Processor.lnk'
            if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
        }
    }

    # 4. updating a monitor that was already on: start it again
    if ($restartTask -and -not $TestMode) { Start-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue }

    # 5. open the app (it guides a new user through the key and Turn on)
    if (-not $NoLaunch) {
        Start-Process -FilePath $psExe -ArgumentList @('-NoProfile', '-STA', '-WindowStyle', 'Hidden', '-File', "`"$appScript`"") -WindowStyle Hidden
    }
} catch {
    Show-InstallMsg ("Setup could not finish.`n`n" + $_.Exception.Message + "`n`nPlease send this message to the repository owner.") 'Error'
    exit 1
}
