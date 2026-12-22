# ReVA API notes

No internal ReVA API documentation exists (as of 2026-12-02). These notes come from ReVA's public config endpoint and the public Open WebUI documentation.

## What ReVA is

From `https://reva.app.rebuildmanufacturing.us/api/config` (public, no sign-in, checked 2026-12-02):

- **Name:** "ReVA - Re:Build's Virtual Assistant (Open WebUI)"
- **Platform:** Open WebUI **v0.8.10**
- **API keys:** enabled (`enable_api_keys: true`). Users create keys under Settings → Account → API Keys once an admin grants permission.
- **Sign-in:** Microsoft (Entra ID) single sign-on

## API basics (Open WebUI, OpenAI-compatible)

| Item | Value |
|---|---|
| Base URL | `https://reva.app.rebuildmanufacturing.us` |
| Auth header | `Authorization: Bearer <API key>` (key starts `sk-`) |
| List models | `GET /api/models` |
| Chat (summary) | `POST /api/chat/completions` |
| Public reference | https://docs.openwebui.com (API endpoints section) |

Example request shape (no real data):

```json
POST /api/chat/completions
{
  "model": "<model id from /api/models>",
  "stream": false,
  "messages": [
    { "role": "system", "content": "<rule's summary instructions + output format>" },
    { "role": "user",   "content": "<time-stamped transcript>" }
  ]
}
```

The answer is in `choices[0].message.content`.

## Models available (from `/api/models`, the owner's key, 2026-12-02)

| Model id | Name in ReVA | Use for this tool? |
|---|---|---|
| `us-gov.anthropic.claude-sonnet-5-5` | ReVA: Sonnet 5.5 (Claude) | **Recommended default:** fast, strong at summaries |
| `us-gov.anthropic.claude-opus-5-5` | ReVA: Opus 5.5 (Claude) | Option for long or complex meetings (slower) |
| `us-gov.anthropic.claude-sonnet-5` | ReVA: Sonnet 5 (Claude) | Older, fallback only |
| `us-gov.anthropic.claude-opus-4-8` | ReVA: Opus 4.8 | Older, fallback only |
| `no-full-context-search` | Claude 5 - No Automatic Knowledge Search | Option if the base models pull in unrelated knowledge-base content |
| `web-search---no-itarcui-data` | Web Search (Opus 4.8) - NO ITAR/CUI DATA | **Never.** Sends queries to the web; ReVA itself labels it no ITAR/CUI. The app must block it. |
| `sharepoint`, `rbm-sales-marketing`, `rbm-policies`, `rbm-lean`, `rbm-hr` | Knowledge-base assistants | **No.** They add unrelated company documents to the answer. |

- The `us-gov.` prefix means the models are hosted in the US government cloud (AWS GovCloud / Bedrock). That's why ReVA is cleared for sensitive and CUI/ITAR work.
- The app's Settings screen should offer only an allowlist (the four `us-gov.anthropic.*` models plus `no-full-context-search`), with Sonnet 5.5 as the default.

## Still to confirm

- [x] `/api/models` works with the owner's key (tested 2026-12-02)
- [x] Live summaries tested 2026-12-02 (fictional samples): structured JSON returned reliably; no unrelated knowledge-base content seen with Sonnet 5.5. Switch to `no-full-context-search` if that ever changes.
- [x] `/api/chat/completions` with `stream: false` works; about 6 s per short meeting
- [ ] Context size for long meetings (1–2 hour transcripts should fit; test with a long sample)
- [ ] Whether ReVA reliably returns structured JSON (valid / title / CUI-ITAR flag / summary) when asked
- [ ] Any rate limits or request size limits set by the ReVA admins
- [ ] Whether API calls are logged or retained by ReVA the same way chat-window conversations are

## Key handling

- Never put the key in a file, script, chat or log.
- The app stores it per user with `app\Set-ReVAKey.ps1`, encrypted with Windows DPAPI so only that Windows account can read it (`%APPDATA%\ReBuild\MeetingProcessor\reva.key`).
