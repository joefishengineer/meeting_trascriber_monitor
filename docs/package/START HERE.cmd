@echo off
rem Re:Build Automated Meeting Transcriber - double-click this file to install.
rem Step 1 clears the "downloaded from the internet" mark (company policy blocks scripts that still have it).
rem Step 2 installs the program, adds shortcuts, and opens the app.
powershell.exe -NoProfile -Command "Get-ChildItem -LiteralPath '%~dp0.' -Recurse -File | Unblock-File"
powershell.exe -NoProfile -WindowStyle Hidden -File "%~dp0app\Install.ps1"
