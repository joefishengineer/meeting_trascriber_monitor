# CuiScan.ps1 - local CUI/ITAR scan. Returns category names only, never matched text.
# "marking" = real marking or statement that something is controlled  -> Restricted
# "mention" = the topic came up in conversation                        -> noted only
# A helpful flag, not a compliance control. Keep this file ASCII-only.

function Find-MPSensitiveMarkings([string]$Text, $Config) {
    $kw = Get-Content -LiteralPath $Config.KeywordsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $markings = New-Object System.Collections.Generic.List[string]
    $mentions = New-Object System.Collections.Generic.List[string]
    foreach ($c in $kw.categories) {
        $opt = [Text.RegularExpressions.RegexOptions]::IgnoreCase
        if ($c.caseSensitive) { $opt = [Text.RegularExpressions.RegexOptions]::None }
        $strength = 'marking'
        if ($c.PSObject.Properties['strength'] -and $c.strength) { $strength = [string]$c.strength }
        foreach ($p in $c.patterns) {
            if ([regex]::IsMatch($Text, [string]$p, $opt)) {
                $list = $markings
                if ($strength -eq 'mention') { $list = $mentions }
                if (-not $list.Contains([string]$c.name)) { $list.Add([string]$c.name) }
                break
            }
        }
    }
    return [pscustomobject]@{ Markings = $markings.ToArray(); Mentions = $mentions.ToArray() }
}
