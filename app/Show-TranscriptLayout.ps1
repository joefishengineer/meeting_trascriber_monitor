<#
.SYNOPSIS
  Shows the LAYOUT of a transcript file with all words masked, so a format problem can be
  diagnosed without revealing what was said.
  Re:Build Automated Meeting Transcriber rev 1.3 (2026-12-16). Point of contact: the repository owner.

.DESCRIPTION
  Every letter becomes "a" (uppercase "A"); digits, colons, spacing and punctuation are kept.
  Example:  "Maria Lopez   0:04"  ->  "Aaaaa Aaaaa   0:04"
  The output is safe to share for troubleshooting. Nothing is sent anywhere.

.EXAMPLE
  .\Show-TranscriptLayout.ps1 "C:\path\to\Meeting-en-US.docx"
#>
param(
    [Parameter(Mandatory = $true)][string]$Path,
    [int]$Lines = 40
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'modules\Common.ps1')
. (Join-Path $PSScriptRoot 'modules\Convert.ps1')

function Hide-MPText([string]$s) {
    $s = [regex]::Replace($s, '[A-Z]', 'A')
    return [regex]::Replace($s, '[a-z]', 'a')
}

$ext = [IO.Path]::GetExtension($Path).ToLowerInvariant()
if ($ext -eq '.docx') {
    $raw = foreach ($p in (Get-MPDocxParagraphs $Path)) { $p -split '\r?\n' }
} else {
    $raw = Get-Content -LiteralPath $Path -Encoding UTF8
}
Write-Host "File type: $ext   Total lines: $(@($raw).Count)"
Write-Host "---- first $Lines lines (letters masked; tabs shown as <TAB>) ----"
$i = 0
foreach ($l in $raw) {
    if ($i -ge $Lines) { break }
    Write-Host ('{0,3}: {1}' -f ($i + 1), (Hide-MPText ($l -replace "`t", '<TAB>')))
    $i++
}
try {
    $t = Get-MPTranscript $Path
    Write-Host '---- what the converter found ----'
    Write-Host "Entries: $(@($t.Entries).Count)   Speakers: $(@($t.Entries | ForEach-Object { $_.Speaker } | Where-Object { $_ } | Select-Object -Unique).Count)   Date found: $([bool]$t.HeaderDate)   Title found: $([bool]$t.HeaderTitle)"
} catch {
    Write-Host "Converter error: $($_.Exception.Message)"
}
