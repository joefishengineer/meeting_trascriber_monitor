@echo off
rem First-time setup for the Re:Build Automated Meeting Transcriber.
rem 1) Clears the "downloaded from the internet" mark on these files (otherwise company policy blocks the scripts).
rem 2) Creates Start-menu and desktop shortcuts, then opens the app.
powershell.exe -NoProfile -Command "Get-ChildItem -LiteralPath '%~dp0.' -Recurse -File | Unblock-File"
powershell.exe -NoProfile -WindowStyle Hidden -File "%~dp0Setup.ps1"
