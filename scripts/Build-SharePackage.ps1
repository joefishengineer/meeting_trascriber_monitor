<#
.SYNOPSIS
  Builds the single end-user zip: data\output\share\AutomatedMeetingTranscriber-v<version>-<date>.zip

.DESCRIPTION
  Top level of the zip is deliberately tiny:
      AutomatedMeetingTranscriber\
        START HERE.cmd        double-click to install
        Install Instructions.html   one-page, Re:Build-styled install guide (screenshots built in)
        app\                  everything else (program, installer, extras\)
          extras\             full guide, process map, sample transcripts, the Meeting Summary skill
  START HERE.cmd runs app\Install.ps1, which copies the program to the user's
  %LOCALAPPDATA%\ReBuild\AutomatedMeetingTranscriber, adds shortcuts and opens the app.
  The zip never contains anyone's settings (config.json), logs, queue or run state, and the
  ReVA key never lives in the app folder. Edit the guides in docs\package\, not in the zip.
#>
param([string]$Version = '1.3')
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$src = Join-Path $project 'app'
$outDir = Join-Path $project 'data\output\share'
$stage = Join-Path $outDir 'AutomatedMeetingTranscriber'
$appStage = Join-Path $stage 'app'
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
if (Test-Path -LiteralPath (Join-Path $outDir 'MeetingProcessor')) { Remove-Item -LiteralPath (Join-Path $outDir 'MeetingProcessor') -Recurse -Force }
New-Item -ItemType Directory -Force -Path $appStage | Out-Null

# 1. the program (no personal data, no dev-only launchers)
$skip = @('config\config.json', 'Setup.cmd', 'Setup.ps1', 'Open Automated Meeting Transcriber.cmd', 'Open Meeting Processor.cmd')
Get-ChildItem -LiteralPath $src -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($src.Length + 1)
    if ($skip -contains $rel -or $rel -like '*.check.json' -or $rel -like 'logs\*' -or $rel -like 'queue\*') { return }
    $dest = Join-Path $appStage $rel
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
    Copy-Item -LiteralPath $_.FullName -Destination $dest
}

# 2. top level: install button + the Install Instructions page (screenshots inlined as data URIs so it is one file)
Copy-Item -LiteralPath (Join-Path $project 'docs\package\START HERE.cmd') -Destination $stage
$html = [IO.File]::ReadAllText((Join-Path $project 'docs\package\Install Instructions.html'))
$imgDir = Join-Path $project 'docs\package\images'
$html = [regex]::Replace($html, 'src="images/([^"]+)"', {
    param($m)
    $img = Join-Path $imgDir $m.Groups[1].Value
    if (-not (Test-Path -LiteralPath $img)) { throw "Missing screenshot: $img" }
    'src="data:image/png;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($img)) + '"'
})
[IO.File]::WriteAllText((Join-Path $stage 'Install Instructions.html'), $html, (New-Object Text.UTF8Encoding($false)))

# 3. extras: full guide, process map, samples, skill
$extras = Join-Path $appStage 'extras'
New-Item -ItemType Directory -Force -Path $extras | Out-Null
Copy-Item -LiteralPath (Join-Path $project 'docs\package\Guide.html') -Destination $extras
Copy-Item -LiteralPath (Join-Path $project 'PROCESS_MAP.html') -Destination $extras
$samples = Join-Path $extras 'samples'
New-Item -ItemType Directory -Force -Path $samples | Out-Null
foreach ($f in 'Weekly Staff Meeting-en-US.docx', 'Atlas Line 3 Retrofit Daily Standup-en-US.docx', 'Falcon Daily Standup-en-US.vtt', 'Supplier Call Notes.txt') {
    Copy-Item -LiteralPath (Join-Path $project "data\samples\$f") -Destination $samples
}
@"
These are MADE-UP meetings for testing. No real people, projects or data.

  Weekly Staff Meeting-en-US.docx                 - general meeting, Teams Word format
  Atlas Line 3 Retrofit Daily Standup-en-US.docx  - project standup, Teams Word format
  Falcon Daily Standup-en-US.vtt                  - standup, Teams caption format
  Supplier Call Notes.txt                         - NOT a transcript: should be refused (tests the safety check)

Copy one into your watched folder; its transcript and summary should appear within about a minute.
"@ | Set-Content -LiteralPath (Join-Path $samples 'About these samples.txt') -Encoding UTF8
$skillZip = Join-Path $project 'skill\meeting-summary.zip'
if (-not (Test-Path -LiteralPath $skillZip)) { $skillZip = Join-Path (Split-Path -Parent $project) 'Skills\meeting-summary.zip' }
if (Test-Path -LiteralPath $skillZip) {
    New-Item -ItemType Directory -Force -Path (Join-Path $extras 'skill') | Out-Null
    Copy-Item -LiteralPath $skillZip -Destination (Join-Path $extras 'skill\meeting-summary.zip')
} else { Write-Warning 'Skills\meeting-summary.zip not found; the package will not include the skill.' }

# 4. zip with forward-slash paths (Compress-Archive in PowerShell 5.1 writes backslashes)
$zip = Join-Path $outDir ('AutomatedMeetingTranscriber-v{0}-{1}.zip' -f $Version, (Get-Date -Format 'yyyyMMdd'))
Get-ChildItem -LiteralPath $outDir -Filter '*MeetingProcessor-*.zip' | Remove-Item -Force
Get-ChildItem -LiteralPath $outDir -Filter 'AutomatedMeetingTranscriber-*.zip' | Remove-Item -Force
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$fs = [IO.File]::Open($zip, 'CreateNew')
$archive = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
try {
    $base = Split-Path -Parent $stage
    foreach ($f in Get-ChildItem -LiteralPath $stage -Recurse -File) {
        $name = $f.FullName.Substring($base.Length + 1) -replace '\\', '/'
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $f.FullName, $name)
    }
} finally { $archive.Dispose(); $fs.Dispose() }
Write-Host "Share package: $zip  ($([math]::Round((Get-Item $zip).Length / 1KB)) KB)"
Write-Host 'Top level of the zip:'
Get-ChildItem -LiteralPath $stage | ForEach-Object { '  ' + $_.Name }
