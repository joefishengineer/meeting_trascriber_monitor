@echo off
rem Opens the Automated Meeting Transcriber management app (no console window stays open).
start "" powershell.exe -NoProfile -STA -WindowStyle Hidden -File "%~dp0MeetingProcessor-App.ps1"
