<#
.SYNOPSIS
  Saves your ReVA API key for the Automated Meeting Transcriber.
  Re:Build Automated Meeting Transcriber rev 1.3 (2026-12-16). Point of contact: the repository owner.

.DESCRIPTION
  The key is typed at a hidden prompt and saved encrypted with Windows DPAPI, so only
  your Windows account on this PC can read it. It is never shown, logged or written in plain text.
  Saved to: %APPDATA%\ReBuild\MeetingProcessor\reva.key
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'modules\Common.ps1')

$sec = Read-Host 'Paste your ReVA API key (input is hidden)' -AsSecureString
if ($sec.Length -lt 10) { Write-Host 'That does not look like a full key. Nothing was saved.'; exit 1 }

$dir = Split-Path -Parent $script:MPKeyPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$sec | ConvertFrom-SecureString | Set-Content -LiteralPath $script:MPKeyPath -Encoding ASCII

Write-Host 'Saved. The key is encrypted for your Windows account only.'
Write-Host 'Tip: clear your clipboard now, then run Test-ReVAConnection.ps1 to check it works.'
