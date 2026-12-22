<#
.SYNOPSIS
  Checks the ReVA connection without sending any meeting data.
  Re:Build Automated Meeting Transcriber rev 1.3 (2026-12-16). Point of contact: the repository owner.

.DESCRIPTION
  Lists the models your key can use and confirms the configured model is available
  and on the allowed list. With -SendTestPrompt it also sends the one-line prompt
  "Reply with the single word OK." and shows the answer.
#>
param(
    [string]$ConfigPath = '',
    [switch]$SendTestPrompt
)
$ErrorActionPreference = 'Stop'
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot 'config\config.json' }
. (Join-Path $PSScriptRoot 'modules\Common.ps1')
. (Join-Path $PSScriptRoot 'modules\ReVA.ps1')

$config = Get-MPConfig $ConfigPath
Write-Host "ReVA address: $($config.ReVA.BaseUrl)"
try {
    $models = Invoke-MPReVARequest $config 'Get' '/api/models' $null
} catch {
    $code = Get-MPHttpStatus $_
    Write-Host "Could not connect (HTTP $code): $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
$ids = @($models.data | ForEach-Object { $_.id })
Write-Host "Connected. Your key can use $($ids.Count) models."

$allModels = @($config.ReVA.Model) + @($config.Rules | ForEach-Object { $_.Model }) | Select-Object -Unique
foreach ($m in $allModels) {
    $ok = $ids -contains $m
    $color = 'Green'; if (-not $ok) { $color = 'Red' }
    Write-Host ("  {0}: {1}" -f $m, $(if ($ok) { 'available' } else { 'NOT available to your key' })) -ForegroundColor $color
}

if ($SendTestPrompt) {
    $body = @{ model = $config.ReVA.Model; stream = $false; messages = @(@{ role = 'user'; content = 'Reply with the single word OK.' }) }
    $r = Invoke-MPReVARequest $config 'Post' '/api/chat/completions' $body
    Write-Host ("Test prompt answer: " + [string]$r.choices[0].message.content)
}
