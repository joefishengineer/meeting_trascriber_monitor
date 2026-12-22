# Validate.ps1 - local structure check (no AI). Keep this file ASCII-only.

function Test-MPTranscript($Transcript, $Config) {
    $entries = @($Transcript.Entries)
    $n = $entries.Count
    if ($n -lt $Config.MinEntries) {
        return [pscustomobject]@{ Ok = $false; Reason = "Found $n time-stamped entries; at least $($Config.MinEntries) are needed. This does not look like a meeting transcript." }
    }
    $chars = ($entries | ForEach-Object { $_.Text.Length } | Measure-Object -Sum).Sum
    if ($chars -lt $Config.MinChars) {
        return [pscustomobject]@{ Ok = $false; Reason = "Only $chars characters of speech found; at least $($Config.MinChars) are needed." }
    }
    $prev = [TimeSpan]::Zero
    $backwards = 0
    foreach ($e in $entries) { if ($e.Start -lt $prev) { $backwards++ }; $prev = $e.Start }
    if ($backwards -gt [math]::Max(2, [int]($n / 10))) {
        return [pscustomobject]@{ Ok = $false; Reason = "Timestamps are out of order in $backwards places; the file may be damaged." }
    }
    return [pscustomobject]@{ Ok = $true; Reason = "$n entries, $chars characters" }
}
