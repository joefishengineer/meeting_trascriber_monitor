# Route.ps1 - pick the routing rule from the meeting title. First match wins.
# Keywords match whole words (case-insensitive), with an optional plural "s":
#   "ELT" matches "ELT Weekly" but not "Belt Review"; "Standup" also matches "Standups".
# Keep this file ASCII-only.

function Test-MPKeywordMatch([string]$Text, [string]$Keyword) {
    if (-not $Text -or -not $Keyword) { return $false }
    $pattern = '(?<![A-Za-z0-9])' + [regex]::Escape($Keyword) + '(?:s)?(?![A-Za-z0-9])'
    return [regex]::IsMatch($Text, $pattern, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
}

function Select-MPRule([string]$Title, [string]$FileName, $Config) {
    foreach ($r in $Config.Rules) {
        foreach ($m in $r.Match) {
            if ((Test-MPKeywordMatch $Title $m) -or (Test-MPKeywordMatch $FileName $m)) { return $r }
        }
    }
    return $Config.DefaultRule
}
