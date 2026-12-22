# Render.ps1 - self-contained HTML summary (Meeting Summary skill layout, Re:Build brand v2.1).
# Single file, all CSS and a tiny theme script inline, no external links.
# Light and dark mode with a toggle; DARK is the default; printing is always light.
# Keep this file ASCII-only (use HTML entities).

$script:MPSummaryCss = @'
:root {
  --bg: #FFFFFF; --surface: #F1F2F1; --text: #1E2024; --muted: #333230; --border: #C8CBCD;
  --th-bg: #333230; --badge-bg: #F1F2F1; --badge-text: #333230; --badge-border: #C8CBCD;
  --type-bg: #333230; --type-text: #FFFFFF; --gold: #A17D24; --red: #BF4242;
}
:root[data-theme="dark"] {
  --bg: #1E2024; --surface: #333230; --text: #F1F2F1; --muted: #C8CBCD; --border: #4A4946;
  --th-bg: #0B0B0B; --badge-bg: #333230; --badge-text: #F1F2F1; --badge-border: #8A8C8D;
  --type-bg: #F1F2F1; --type-text: #1E2024;
}
*, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
body { font-family: Arial, Helvetica, sans-serif; font-size: 14px; line-height: 1.6; color: var(--text); background: var(--bg); padding: 32px 16px 48px; }
.container { max-width: 760px; margin: 0 auto; }
.eyebrow { font-size: 11px; font-weight: 700; letter-spacing: 0.12em; text-transform: uppercase; color: var(--muted); margin-bottom: 6px; }
.eyebrow span { color: var(--gold); }
.header { position: relative; margin-bottom: 28px; padding-bottom: 16px; border-bottom: 3px solid var(--gold); }
.header h1 { font-size: 22px; font-weight: 700; margin-bottom: 8px; padding-right: 110px; color: var(--text); }
.theme-toggle { position: absolute; top: 0; right: 0; font: inherit; font-size: 12px; font-weight: 700; padding: 4px 12px; border-radius: 4px;
  border: 1px solid var(--badge-border); background: var(--badge-bg); color: var(--badge-text); cursor: pointer; }
.theme-toggle:hover, .theme-toggle:focus-visible { border-color: var(--gold); outline: none; }
.badges { display: flex; gap: 8px; flex-wrap: wrap; margin-top: 6px; }
.badge { display: inline-block; padding: 2px 10px; border-radius: 4px; font-size: 12px; font-weight: 700; background: var(--badge-bg); color: var(--badge-text); border: 1px solid var(--badge-border); }
.badge.type { background: var(--type-bg); color: var(--type-text); border-color: var(--type-bg); }
.badge.red { background: transparent; color: var(--red); border-color: var(--red); }
.flag { border: 2px solid var(--red); border-radius: 4px; padding: 10px 14px; margin-bottom: 20px; font-size: 13px; }
.flag strong { color: var(--red); }
.section { margin-bottom: 28px; }
.section-title { font-size: 12px; font-weight: 700; color: var(--muted); margin-bottom: 10px; padding: 0 0 4px 8px; border-bottom: 1px solid var(--border); border-left: 3px solid var(--gold); text-transform: uppercase; letter-spacing: 0.06em; }
.overview-grid { display: grid; grid-template-columns: 140px 1fr; gap: 4px 12px; }
.overview-label { font-weight: 700; color: var(--muted); font-size: 13px; }
.overview-value { font-size: 13px; }
.alert { border-radius: 4px; padding: 12px 16px; margin-bottom: 8px; }
.alert-amber { background: var(--surface); border: 1px solid var(--border); border-left: 4px solid var(--gold); }
.alert ul { padding-left: 18px; }
.alert li { margin-bottom: 4px; font-size: 13px; }
.decision { border: 1px solid var(--border); border-left: 4px solid var(--gold); border-radius: 4px; padding: 12px 16px; margin-bottom: 12px; background: var(--bg); }
.decision p { font-size: 13px; margin-bottom: 4px; }
.decision strong { color: var(--text); }
.pain-card { border: 1px solid var(--border); border-radius: 4px; padding: 12px 16px; margin-bottom: 10px; background: var(--bg); }
.pain-card .pain-title { font-weight: 700; font-size: 13px; margin-bottom: 4px; }
.pain-card p { font-size: 13px; }
.sev { display: inline-block; margin-left: 8px; padding: 0 8px; border-radius: 4px; font-size: 11px; font-weight: 700; border: 1px solid #8A8C8D; color: var(--text); }
.sev.high { border-color: var(--red); color: var(--red); }
.sev.medium { border-color: var(--gold); background: var(--surface); }
blockquote { border-left: 3px solid var(--gold); margin: 8px 0; padding: 8px 16px; background: var(--surface); font-style: italic; font-size: 13px; color: var(--text); }
.muted { color: var(--muted); font-style: italic; font-size: 13px; }
ul { padding-left: 20px; }
ul li { margin-bottom: 4px; font-size: 13px; }
table { width: 100%; border-collapse: collapse; font-size: 13px; margin-top: 4px; }
thead tr { background: var(--th-bg); color: #FFFFFF; }
thead th { padding: 8px 12px; text-align: left; font-weight: 700; }
tbody tr:nth-child(even) { background: var(--surface); }
tbody tr:nth-child(odd) { background: var(--bg); }
tbody td { padding: 7px 12px; border-bottom: 1px solid var(--border); vertical-align: top; }
ol { padding-left: 20px; }
ol li { margin-bottom: 6px; font-size: 13px; }
.footer { margin-top: 48px; padding-top: 12px; border-top: 1px solid var(--border); text-align: center; font-size: 11px; color: var(--muted); }
@media (max-width: 520px) { .overview-grid { grid-template-columns: 1fr; } .overview-label { margin-top: 6px; } }
@media print {
  :root, :root[data-theme="dark"] {
    --bg: #FFFFFF; --surface: #F1F2F1; --text: #1E2024; --muted: #333230; --border: #C8CBCD;
    --th-bg: #333230; --badge-bg: #F1F2F1; --badge-text: #333230; --badge-border: #C8CBCD; --type-bg: #333230; --type-text: #FFFFFF;
  }
  body { padding: 0; } .section { break-inside: avoid; } .theme-toggle { display: none; }
}
'@

# Dark by default; the reader's choice is remembered in this browser when storage is available.
$script:MPThemeScript = @'
(function () {
  var root = document.documentElement, btn = document.getElementById('themeToggle');
  function apply(t) {
    root.setAttribute('data-theme', t);
    btn.textContent = (t === 'dark') ? 'Light mode' : 'Dark mode';
    try { localStorage.setItem('mp-theme', t); } catch (e) { }
  }
  var saved = 'dark';
  try { saved = localStorage.getItem('mp-theme') || 'dark'; } catch (e) { }
  apply(saved);
  btn.addEventListener('click', function () { apply(root.getAttribute('data-theme') === 'dark' ? 'light' : 'dark'); });
})();
'@

function ConvertTo-MPHtml($Text) { return [System.Net.WebUtility]::HtmlEncode([string]$Text) }

function Get-MPItems($Value) { return @(@($Value) | Where-Object { $null -ne $_ -and ([string]$_).Trim() } | ForEach-Object { [string]$_ }) }

function Add-MPSection([Text.StringBuilder]$Sb, [string]$Title, [string]$InnerHtml) {
    [void]$Sb.AppendLine('<div class="section">')
    [void]$Sb.AppendLine("<div class=""section-title"">$(ConvertTo-MPHtml $Title)</div>")
    [void]$Sb.AppendLine($InnerHtml)
    [void]$Sb.AppendLine('</div>')
}

function Format-MPHtmlList($Items, [string]$Tag = 'ul', [string]$Empty = 'None recorded.') {
    $list = Get-MPItems $Items
    if ($list.Count -eq 0) { return "<p class=""muted"">$(ConvertTo-MPHtml $Empty)</p>" }
    $li = ($list | ForEach-Object { "<li>$(ConvertTo-MPHtml $_)</li>" }) -join "`n"
    return "<$Tag>`n$li`n</$Tag>"
}

function Format-MPOverviewGrid($Pairs) {
    $rows = foreach ($p in $Pairs) {
        "<div class=""overview-label"">$(ConvertTo-MPHtml $p[0])</div><div class=""overview-value"">$(ConvertTo-MPHtml $p[1])</div>"
    }
    return "<div class=""overview-grid"">`n$($rows -join "`n")`n</div>"
}

function Format-MPSummaryHtml($Meeting, $Ai, [string]$RuleName, [string]$ModelLabel, [string]$MeetingType, [string]$TranscriptFileName) {
    $isInterview = ($MeetingType -eq 'Interview')
    $dur = '[Not recorded]'
    if ($Meeting.DurationSec) { $dur = Format-MPDuration $Meeting.DurationSec }
    $dateText = $Meeting.Date.ToString('yyyy-MM-dd')
    $typeText = 'General Meeting'
    if ($isInterview) { $typeText = 'Discovery Interview' }

    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('<!DOCTYPE html>')
    [void]$sb.AppendLine('<html lang="en" data-theme="dark"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
    [void]$sb.AppendLine("<title>$(ConvertTo-MPHtml $Meeting.Title) - Summary</title>")
    [void]$sb.AppendLine("<style>`n$script:MPSummaryCss</style></head><body><div class=""container"">")

    if ($Meeting.Flagged) {
        [void]$sb.AppendLine("<div class=""flag""><strong>FLAGGED: possible CUI/ITAR content</strong> ($(ConvertTo-MPHtml (@($Meeting.FlagCategories) -join '; '))). Saved to the Restricted folder. Handle under Re:Build export-control rules.</div>")
    }

    # header
    $h1 = ConvertTo-MPHtml $Meeting.Title
    if ($isInterview -and $Ai.interviewee -and $Ai.interviewee.name -and [string]$Ai.interviewee.name -notmatch '^\[') {
        $h1 = ConvertTo-MPHtml $Ai.interviewee.name
        if ($Ai.interviewee.role -and [string]$Ai.interviewee.role -notmatch '^\[') { $h1 += ' &middot; ' + (ConvertTo-MPHtml $Ai.interviewee.role) }
    }
    [void]$sb.AppendLine('<div class="header">')
    [void]$sb.AppendLine('<button class="theme-toggle" id="themeToggle" type="button" aria-label="Switch between light and dark mode">Light mode</button>')
    [void]$sb.AppendLine('<div class="eyebrow">Re:Build Manufacturing <span>&middot;</span> Meeting Summary</div>')
    [void]$sb.AppendLine("<h1>$h1</h1>")
    [void]$sb.AppendLine('<div class="badges">')
    [void]$sb.AppendLine("<span class=""badge"">$dateText</span>")
    if (-not $isInterview) { [void]$sb.AppendLine("<span class=""badge"">$(ConvertTo-MPHtml $dur)</span>") }
    [void]$sb.AppendLine("<span class=""badge type"">$typeText</span>")
    if ($Meeting.Flagged) { [void]$sb.AppendLine('<span class="badge red">CUI/ITAR flagged</span>') }
    elseif (@($Meeting.Mentions).Count -gt 0) { [void]$sb.AppendLine('<span class="badge">CUI/ITAR mentioned only</span>') }
    [void]$sb.AppendLine('</div></div>')

    if ($isInterview) {
        $iv = $Ai.interviewee
        $pairs = @(
            @('Interviewee', [string]$iv.name), @('Role', [string]$iv.role), @('Background', [string]$iv.background),
            @('Product area', [string]$iv.product_area), @('Experience', [string]$iv.experience), @('Date', $dateText), @('Duration', $dur))
        Add-MPSection $sb 'Interviewee Context' (Format-MPOverviewGrid $pairs)

        $cards = foreach ($p in @($Ai.pain_points)) {
            if (-not $p) { continue }
            $sev = ([string]$p.severity).Trim(); if (-not $sev) { $sev = 'Medium' }
            $cls = $sev.ToLowerInvariant()
            "<div class=""pain-card""><div class=""pain-title"">$(ConvertTo-MPHtml $p.title)<span class=""sev $cls"">$(ConvertTo-MPHtml $sev)</span></div><p>$(ConvertTo-MPHtml $p.detail)</p></div>"
        }
        if (-not $cards) { $cards = '<p class="muted">None recorded.</p>' }
        Add-MPSection $sb 'Key Pain Points' ($cards -join "`n")
        Add-MPSection $sb 'Workflow Insights' (Format-MPHtmlList $Ai.workflow_insights)
        Add-MPSection $sb 'Collaboration Patterns' (Format-MPHtmlList $Ai.collaboration_patterns)
        Add-MPSection $sb 'Desired Improvements' (Format-MPHtmlList $Ai.desired_improvements)
        Add-MPSection $sb 'Role-Specific Themes' (Format-MPHtmlList $Ai.role_specific_themes)
        $quotes = (Get-MPItems $Ai.quotes | ForEach-Object { "<blockquote>$(ConvertTo-MPHtml $_)</blockquote>" }) -join "`n"
        if (-not $quotes) { $quotes = '<p class="muted">None recorded.</p>' }
        Add-MPSection $sb 'Notable Quotes' $quotes
        Add-MPSection $sb 'Cross-Cutting Themes' (Format-MPHtmlList $Ai.cross_cutting_themes)
    } else {
        $pairs = @(@('Date', $dateText), @('Duration', $dur), @('Attendees', (@($Meeting.Speakers) -join ', ')), @('Purpose', [string]$Ai.purpose))
        Add-MPSection $sb 'Meeting Overview' (Format-MPOverviewGrid $pairs)
        Add-MPSection $sb 'Key Discussion Points' (Format-MPHtmlList $Ai.discussion_points)

        $dec = foreach ($d in @($Ai.decisions)) {
            if (-not $d -or -not ([string]$d.decision).Trim()) { continue }
            "<div class=""decision""><p><strong>Decision:</strong> $(ConvertTo-MPHtml $d.decision)</p><p><strong>Rationale:</strong> $(ConvertTo-MPHtml $d.rationale)</p><p><strong>Owner:</strong> $(ConvertTo-MPHtml $d.owner)</p><p><strong>Impact:</strong> $(ConvertTo-MPHtml $d.impact)</p></div>"
        }
        if (-not $dec) { $dec = '<p class="muted">No formal decisions made; discussion focused on information sharing and alignment.</p>' }
        Add-MPSection $sb 'Decisions Made' ($dec -join "`n")

        $rows = foreach ($a in @($Ai.action_items)) {
            if (-not $a -or -not ([string]$a.action).Trim()) { continue }
            $owner = [string]$a.owner; if (-not $owner.Trim()) { $owner = '[Unassigned]' }
            $due = [string]$a.due; if (-not $due.Trim()) { $due = '[TBD]' }
            "<tr><td>$(ConvertTo-MPHtml $a.action)</td><td>$(ConvertTo-MPHtml $owner)</td><td>$(ConvertTo-MPHtml $due)</td><td>$(ConvertTo-MPHtml $a.dependencies)</td></tr>"
        }
        if ($rows) {
            $tbl = "<table><thead><tr><th>Action</th><th>Owner</th><th>Due Date</th><th>Dependencies</th></tr></thead><tbody>`n$($rows -join "`n")`n</tbody></table>"
        } else { $tbl = '<p class="muted">No action items recorded.</p>' }
        Add-MPSection $sb 'Action Items' $tbl

        Add-MPSection $sb 'Follow-up Required' (Format-MPHtmlList $Ai.follow_up)
        $risks = Get-MPItems $Ai.risks
        if ($risks.Count -gt 0) {
            Add-MPSection $sb 'Key Risks or Blockers' ("<div class=""alert alert-amber"">" + (Format-MPHtmlList $risks) + '</div>')
        }
        Add-MPSection $sb 'Next Steps' (Format-MPHtmlList $Ai.next_steps 'ol')
    }

    foreach ($cs in @($Ai.custom_sections)) {
        if (-not $cs -or -not ([string]$cs.title).Trim()) { continue }
        Add-MPSection $sb ([string]$cs.title) (Format-MPHtmlList $cs.items)
    }

    [void]$sb.AppendLine('<div class="footer">')
    [void]$sb.AppendLine("Generated with ReVA ($(ConvertTo-MPHtml $ModelLabel)) &middot; Automated Meeting Transcriber rev $script:MPVersion &middot; Rule: $(ConvertTo-MPHtml $RuleName) &middot; Contact: $(ConvertTo-MPHtml $script:MPContact)<br>")
    [void]$sb.AppendLine("Full transcript: $(ConvertTo-MPHtml $TranscriptFileName). Check important details against it.<br>")
    [void]$sb.AppendLine('This document was prepared with the assistance of secure AI tools.')
    [void]$sb.AppendLine('</div>')
    [void]$sb.AppendLine("</div><script>`n$script:MPThemeScript</script></body></html>")
    return $sb.ToString()
}
