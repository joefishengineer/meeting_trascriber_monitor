# IT and compliance requests: Automated Meeting Transcriber

Open items the owner is working through with IT. Phases 1–2 don't depend on these.

| # | Request | Needed for | Owner | Status |
|---|---|---|---|---|
| 1 | Approve **ffmpeg** and **whisper.cpp** (plus a Whisper model file) on Re:Build laptops for fully local transcription. No data leaves the machine. | Phase 3 (video/audio) | the owner → IT | Open |
| 2 | Is the Microsoft Graph **online meeting transcripts** API available in our GCC High tenant, and would IT grant consent (e.g. `OnlineMeetingTranscript.Read`) for a user-run tool? | Phase 4 (Teams auto-pull) | the owner → IT | Open |
| 3 | Review the CUI/ITAR flagging approach (keyword list + ReVA check → Restricted folder, metadata-only log). Confirm the Restricted folder location and who can access it. | Phase 1 sign-off before sharing | the owner → Export control / Security | Open |
| 4 | Confirm whether running unsigned PowerShell scripts is allowed on laptops, or whether the package needs code signing / Intune deployment. | Phase 2 (sharing) | the owner → IT | Open |
| 5 | ReVA API documentation: endpoint, authentication, request/response format, custom instructions per request, size limits, rate limits. | Phase 1 | the owner → ReVA team | Mostly resolved: ReVA is Open WebUI v0.8.10 (standard API, see `docs\reva-api\REVA_API_NOTES.md`). Still ask about rate limits and retention of API calls. |

*Last updated: 2026-12-02*
*This document was prepared with the assistance of secure AI tools.*
