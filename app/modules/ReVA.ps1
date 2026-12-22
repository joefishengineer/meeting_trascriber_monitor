# ReVA.ps1 - ReVA (Open WebUI) connection. OpenAI-compatible API.
# ReVA returns the Meeting Summary skill sections as JSON; Render.ps1 turns them into HTML.
# The API key is stored per Windows user, encrypted with DPAPI (Set-ReVAKey.ps1).
# Keep this file ASCII-only.

$script:MPPromptCommon = @'
You are processing a meeting transcript for Re:Build Manufacturing's automated meeting summary tool.
Respond with ONLY one JSON object and no other text. All string values are plain text (no Markdown, no HTML).

Always include these keys:
  "is_meeting_transcript": true or false (false if the text is not a transcript of a spoken meeting)
  "reason": short explanation for the value above
  "title": short descriptive meeting title, at most 10 words
  "sensitive_flag": true ONLY if the transcript itself appears to contain controlled information: ITAR or EAR technical data (specific designs, drawings, specifications, processes, performance data for defense or export-controlled items), CUI content, or document markings read aloud. Set it to false when people only DISCUSS policies, training, or how to handle or mark ITAR/CUI material, or say that some file or project is ITAR without revealing its controlled content.
  "sensitive_categories": array of short category names (for example "CUI", "ITAR technical data"); empty if sensitive_flag is false; never quote the transcript
  "custom_sections": array of {"title": string, "items": [strings]} for any custom sections requested at the end of this prompt; empty array if none
'@

$script:MPPromptGeneral = @'
MEETING TYPE: General meeting. Also include (target 400-600 words of content in total):
  "purpose": 1-2 sentences on why the meeting was held
  "discussion_points": 4-8 strings; the main topics, focusing on the what and why, not a play-by-play
  "decisions": array of {"decision", "rationale", "owner", "impact"}; owner must be a specific person named in the transcript, otherwise "[Unassigned]"; empty array if no formal decisions were made
  "action_items": array of {"action", "owner", "due", "dependencies"}; owner "[Unassigned]" if no one was named; due "[TBD]" if no date was stated; dependencies "None" if none
  "follow_up": array of strings: open questions, topics needing more discussion, stakeholders to inform, next meeting if scheduled
  "risks": array of strings: risks, concerns, blockers and any mitigation discussed; empty array if none
  "next_steps": array of strings: immediate next actions with timeline, in order
'@

$script:MPPromptInterview = @'
MEETING TYPE: Interview / discovery. Also include (target 800-1200 words of content in total):
  "interviewee": {"name", "role", "background", "product_area", "experience"}; use "[Not stated]" where unknown
  "pain_points": array of {"title", "detail", "severity"}; severity is exactly "High", "Medium" or "Low"
  "workflow_insights": array of strings: how the interviewee works today; key steps, tools, handoffs
  "collaboration_patterns": array of strings: who they work with, how, and where friction arises
  "desired_improvements": array of strings: what they asked for or implied they need
  "role_specific_themes": array of strings
  "quotes": 2-4 strings, each a verbatim quote from the interviewee (exact words from the transcript)
  "cross_cutting_themes": array of strings: themes that connect to broader company patterns
'@

$script:MPPromptRules = @'
Rules: ground every item in the transcript. Never invent names, dates, numbers or owners. Write [TBD], [Unassigned] or [Not recorded] for gaps instead of guessing.

Custom sections and extra instructions for this meeting:
'@

function Get-MPReVAKey {
    if (-not (Test-Path -LiteralPath $script:MPKeyPath)) {
        throw 'NOKEY: No ReVA API key is saved for this Windows account. Run Set-ReVAKey.ps1 first.'
    }
    $sec = (Get-Content -LiteralPath $script:MPKeyPath -Raw).Trim() | ConvertTo-SecureString
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

function Invoke-MPReVARequest($Config, [string]$Method, [string]$Path, $Body) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $key = Get-MPReVAKey
    $params = @{
        Uri             = $Config.ReVA.BaseUrl + $Path
        Method          = $Method
        Headers         = @{ Authorization = "Bearer $key" }
        UseBasicParsing = $true
        TimeoutSec      = $Config.ReVA.TimeoutSec
    }
    if ($null -ne $Body) {
        $params.Body = [Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Depth 10))
        $params.ContentType = 'application/json; charset=utf-8'
    }
    $resp = Invoke-WebRequest @params
    $text = [Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray())
    return ($text | ConvertFrom-Json)
}

function Get-MPHttpStatus($ErrorRecord) {
    try { return [int]$ErrorRecord.Exception.Response.StatusCode } catch { return 0 }
}

function ConvertFrom-MPReVAJson([string]$Content, [string]$MeetingType) {
    $c = $Content.Trim()
    $s = $c.IndexOf('{')
    $e = $c.LastIndexOf('}')
    if ($s -lt 0 -or $e -le $s) { throw 'ReVA answered, but not in the expected format.' }
    $o = $c.Substring($s, $e - $s + 1) | ConvertFrom-Json
    if (-not $o.PSObject.Properties['is_meeting_transcript']) { throw "ReVA's answer is missing 'is_meeting_transcript'." }
    if ($o.is_meeting_transcript) {
        $need = 'discussion_points'
        if ($MeetingType -eq 'Interview') { $need = 'pain_points' }
        if (-not $o.PSObject.Properties[$need]) { throw "ReVA's answer is missing '$need'." }
    }
    return $o
}

function Get-MPMockAnalysis([string]$TranscriptMarkdown, [string]$Instructions, [string]$Title, [string]$MeetingType) {
    $flag = [regex]::IsMatch($TranscriptMarkdown, 'ITAR-controlled|marked CUI')
    $n = ([regex]::Matches($TranscriptMarkdown, '(?m)^\[\d')).Count
    $cats = @(); if ($flag) { $cats = @('Mock: controlled marking mentioned') }
    $custom = @()
    if ($Instructions.Trim()) { $custom = @([pscustomobject]@{ title = 'Custom section (mock)'; items = @("Would follow: $($Instructions.Trim())") }) }
    $o = [ordered]@{
        is_meeting_transcript = ($n -ge 1); reason = 'Mock mode: ReVA was not called.'; title = $Title
        sensitive_flag = $flag; sensitive_categories = $cats; custom_sections = $custom
    }
    if ($MeetingType -eq 'Interview') {
        $o.interviewee = [pscustomobject]@{ name = '[Mock]'; role = '[Mock]'; background = '[Not stated]'; product_area = '[Not stated]'; experience = '[Not stated]' }
        $o.pain_points = @([pscustomobject]@{ title = 'Mock pain point'; detail = 'Placeholder text (test mode).'; severity = 'High' })
        $o.workflow_insights = @('Mock insight'); $o.collaboration_patterns = @('Mock pattern'); $o.desired_improvements = @('Mock improvement')
        $o.role_specific_themes = @('Mock theme'); $o.quotes = @('Mock quote.'); $o.cross_cutting_themes = @('Mock theme')
    } else {
        $o.purpose = "MOCK SUMMARY (test mode). ReVA was not called. Transcript turns: $n."
        $o.discussion_points = @('Mock discussion point one', 'Mock discussion point two')
        $o.decisions = @([pscustomobject]@{ decision = 'Mock decision'; rationale = 'Test'; owner = '[Unassigned]'; impact = 'None' })
        $o.action_items = @([pscustomobject]@{ action = 'Mock action'; owner = '[Unassigned]'; due = '[TBD]'; dependencies = 'None' })
        $o.follow_up = @('Mock follow-up'); $o.risks = @('Mock risk'); $o.next_steps = @('Mock next step')
    }
    return [pscustomobject]$o
}

function Invoke-MPReVAAnalysis($Config, [string]$Mode, [string]$TranscriptMarkdown, [string]$Instructions, [string]$Title, [string]$Model, [string]$MeetingType = 'General') {
    if ($Mode -eq 'Mock') { return Get-MPMockAnalysis $TranscriptMarkdown $Instructions $Title $MeetingType }

    $typeBlock = $script:MPPromptGeneral
    if ($MeetingType -eq 'Interview') { $typeBlock = $script:MPPromptInterview }
    $extra = $Instructions
    if (-not $extra -or -not $extra.Trim()) { $extra = 'None.' }
    $system = $script:MPPromptCommon + "`n" + $typeBlock + "`n" + $script:MPPromptRules + "`n" + $extra

    $body = @{
        model    = $Model
        stream   = $false
        messages = @(
            @{ role = 'system'; content = $system },
            @{ role = 'user'; content = $TranscriptMarkdown }
        )
    }
    $lastErr = $null
    for ($i = 1; $i -le $Config.ReVA.Retries; $i++) {
        try {
            $r = Invoke-MPReVARequest $Config 'Post' '/api/chat/completions' $body
            return ConvertFrom-MPReVAJson ([string]$r.choices[0].message.content) $MeetingType
        } catch {
            $lastErr = $_
            $code = Get-MPHttpStatus $_
            if ($_.Exception.Message -like 'NOKEY:*' -or @(400, 401, 403, 404) -contains $code) { break }
            if ($i -lt $Config.ReVA.Retries) { Start-Sleep -Seconds $Config.ReVA.RetryDelaySec }
        }
    }
    $code = Get-MPHttpStatus $lastErr
    $msg = $lastErr.Exception.Message
    if ($msg -like 'NOKEY:*') { throw ($msg -replace '^NOKEY:\s*', '') }
    if ($code -eq 401 -or $code -eq 403) { throw "ReVA rejected the API key (HTTP $code). Run Set-ReVAKey.ps1 with a valid key." }
    if ($code -eq 404) { throw "ReVA address or model not found (HTTP 404). Check the model name in settings." }
    if ($code -eq 400) { throw "ReVA refused the request (HTTP 400). The transcript may be too long for one request." }
    throw "ReVA did not respond after $($Config.ReVA.Retries) tries: $msg"
}
