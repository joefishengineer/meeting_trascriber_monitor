<#
.SYNOPSIS
  End-to-end test with the FICTIONAL samples. ReVA is not called (mock mode) unless -Live is given.

.DESCRIPTION
  Builds a throwaway folder set under data\output\test-run, copies the samples into its
  drop folder, runs the engine once, and prints what happened. Safe to run repeatedly.
  -Live sends the fictional samples to ReVA with your saved key (no real meeting data).
#>
param([switch]$Live)
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$run = Join-Path $project 'data\output\test-run'
if (Test-Path -LiteralPath $run) { Remove-Item -LiteralPath $run -Recurse -Force }
$drop = Join-Path $run 'Drop Here'
New-Item -ItemType Directory -Force -Path $drop | Out-Null

Copy-Item (Join-Path $project 'data\samples\*') $drop -Exclude '*.md'
# one extra copy whose title no rule matches, to test the default folders
# (.vtt has no title inside, so the file name decides the route)
Copy-Item (Join-Path $project 'data\samples\Falcon Daily Standup-en-US.vtt') (Join-Path $drop 'Leadership Sync-en-US.vtt')
# the same standup as .docx AND .vtt-style text, to test duplicate handling: use a .txt copy of the docx text
# (same base name, different format, same length -> the .txt must be deleted as a duplicate)
$atlas = Join-Path $project 'data\samples\Atlas Line 3 Retrofit Daily Standup-en-US.docx'
if (Test-Path -LiteralPath $atlas) {
    . (Join-Path $project 'app\modules\Common.ps1'); . (Join-Path $project 'app\modules\Convert.ps1')
    $tx = Get-MPTranscript $atlas
    $lines = @('Atlas Line 3 Retrofit Daily Standup') + @($tx.Entries | ForEach-Object { '[{0}] {1}: {2}' -f (Format-MPTime $_.Start), $_.Speaker, $_.Text })
    Set-Content -LiteralPath (Join-Path $drop 'Atlas Line 3 Retrofit Daily Standup-en-US.txt') -Value $lines -Encoding UTF8
    Copy-Item $atlas $drop
}
# a meeting that only TALKS ABOUT ITAR (should be saved normally, mention noted)
Set-Content -LiteralPath (Join-Path $drop 'Process Systems Review.txt') -Encoding UTF8 -Value @(
    'Process Systems Review',
    '[00:00:05] Pat Lee: Quick one today. We need a better way to know which A3 files are ITAR before we load them anywhere.',
    '[00:00:20] Sam Ruiz: Agreed. Right now the marking rules for ITAR folders are inconsistent across sites.',
    '[00:00:41] Pat Lee: Let us draft a one-page checklist for how to label folders and review it next week.',
    '[00:01:02] Sam Ruiz: I will draft it by Friday and send it to the team for comments.'
)
# a video file, to test the "needs Phase 3" stop
Set-Content -LiteralPath (Join-Path $drop 'Plant Tour Recording.mp4') -Value 'not a real video' -Encoding ASCII
# make the copies look settled
Get-ChildItem -LiteralPath $drop | ForEach-Object { $_.LastWriteTime = (Get-Date).AddMinutes(-5) }

$cfg = [ordered]@{
    allowedRoot             = '%OneDriveCommercial%'
    dataFolder              = $run
    watchFolders            = @($drop)
    defaultTranscriptFolder = (Join-Path $run 'Default\Transcripts')
    defaultSummaryFolder    = (Join-Path $run 'Default\Summaries')
    restrictedFolder        = (Join-Path $run 'Restricted')
    failedFolder            = ''
    rules = @(
        [ordered]@{ name = 'Weekly Staff Meeting'; match = @('Staff Meeting'); aiAllowed = $true
                    transcriptFolder = (Join-Path $run 'Staff Meeting\Transcripts'); summaryFolder = (Join-Path $run 'Staff Meeting\Summaries'); instructions = '' },
        [ordered]@{ name = 'Falcon standups'; match = @('Falcon Daily Standup'); aiAllowed = $true
                    transcriptFolder = (Join-Path $run 'Falcon\Standups\Transcripts'); summaryFolder = (Join-Path $run 'Falcon\Standups\Summaries')
                    instructions = 'Summarize as a standup. For each person: Yesterday, Today, Blockers. Then a table of action items (Owner | Action | Due).' },
        [ordered]@{ name = 'Falcon program'; match = @('Falcon'); aiAllowed = $true
                    transcriptFolder = (Join-Path $run 'Falcon\Transcripts'); summaryFolder = (Join-Path $run 'Falcon\Summaries'); instructions = '' },
        [ordered]@{ name = 'Discovery interviews (test)'; match = @('Leadership Sync'); aiAllowed = $true; meetingType = 'Interview'
                    transcriptFolder = (Join-Path $run 'Interviews\Transcripts'); summaryFolder = (Join-Path $run 'Interviews\Summaries'); instructions = '' },
        [ordered]@{ name = 'Safety huddles (AI not allowed - test)'; match = @('Safety Huddle'); aiAllowed = $false
                    transcriptFolder = (Join-Path $run 'Safety\Transcripts'); summaryFolder = ''; instructions = '' }
    )
    reva = [ordered]@{ baseUrl = 'https://reva.app.rebuildmanufacturing.us'; model = 'us-gov.anthropic.claude-sonnet-5-5'
                       mode = $(if ($Live) { 'Live' } else { 'Mock' }); timeoutSec = 300; retries = 2; retryDelaySec = 5; queueRetryMinutes = 15 }
    pollSeconds = 15; minEntries = 3; minChars = 200; notifications = $false
}
$cfgPath = Join-Path $run 'config.test.json'
$cfg | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $cfgPath -Encoding UTF8

& (Join-Path $project 'app\Start-MeetingProcessor.ps1') -ConfigPath $cfgPath -Once

Write-Host ''
Write-Host '==== Left in drop folder ===='
Get-ChildItem -LiteralPath $drop | ForEach-Object { '  ' + $_.Name }
Write-Host '==== Saved files ===='
Get-ChildItem -LiteralPath $run -Recurse -File -Include *.md, *.html | Where-Object { $_.DirectoryName -ne $drop } | ForEach-Object { '  ' + $_.FullName.Substring($run.Length + 1) }
Write-Host '==== Activity log ===='
Import-Csv (Join-Path $run 'logs\activity-log.csv') | Format-Table SourceFile, Outcome, Rule, AIUsed, Flagged, FlagSources, Mentions, Reason -AutoSize -Wrap
