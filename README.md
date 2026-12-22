# README
## Automated Meeting Transcriber: Quick Start

**Read this first.** This is a 2-minute overview. For full details, see `MASTER_OPERATIONS_GUIDE.md`. To see the workflow, open `PROCESS_MAP.html`.

*Naming:* the tool is called **Automated Meeting Transcriber**. This project lives in the folder *Skills\Meeting Summary with folder monitor* (see `WHICH IS WHICH.md`), and a few internal names keep `MeetingProcessor` so nothing already running breaks.

> **Status (2026-12-02):** Phases 1 and 2 are done. Open **Automated Meeting Transcriber** from the Start menu and click **Turn on**; it then runs in the background and starts at every sign-in. To share, run `scripts\Build-SharePackage.ps1`. Phases 3 and 4 wait on IT.

---

## You need your own AI API key

No key is included in this download. To get summaries you need an account and API key for the AI service you use. Without one you only get transcripts (set **AI allowed = No** on your rules and default).

**Important: as shipped, this app only works with ReVA, a private company AI.** To use a different AI:

- It must run on Open WebUI, or offer the same `/api/models` and `/api/chat/completions` addresses. A plain OpenAI, Anthropic or Google key will not work without code changes.
- In `app\config\config.json`, change `baseUrl` to your server and `model` to your model ID.
- In `app\modules\Common.ps1`, add that model ID to `$script:MPAllowedModels`.
- Save your key with `app\Set-ReVAKey.ps1`. It is stored encrypted for your Windows account only.
- Settings screen: its model list shows ReVA models only, and saving there can put a ReVA model back. Edit the model list in `app\MeetingProcessor-App.ps1` (`$script:ModelLabels`) too.

Only send meetings to an AI service that is approved for what is said in them.

---

## What This Project Does

The app watches folders for meeting transcripts and recordings. It turns each one into a time-stamped transcript on the laptop, checks it, scans for CUI/ITAR, sends it to **ReVA** for a summary (unless the meeting's rule says AI isn't allowed), and files the transcript and summary into the folders chosen for that type of meeting. Every run is logged, and anything flagged goes to a Restricted folder.

---

## Most Common Task (once built)

1. Download the Teams transcript, or let it land in the watched folder.
2. Drop it in your **drop folder**. That's the only manual step.
3. Within a few minutes, a Windows notification says it's done, or what went wrong.
4. Find `YYYY-MM-DD Meeting Title - Transcript.md` and `- Summary.md` in the folders set by that meeting's rule.
5. If you were notified of a failure, the original is still in the drop folder. Check the Activity screen for the reason.
6. To add or change where a meeting type goes, open the app and go to **Rules**.

---

## Where to Find Things

| Looking for… | Go to |
|---|---|
| How the workflow runs | `PROCESS_MAP.html` (readable) · `MISSION.md` (master diagram) |
| How to operate, troubleshoot, recover | `MASTER_OPERATIONS_GUIDE.md` |
| What changed | `CHANGELOG.md` |
| Working rules for AI on this project | `AI_PROJECT_STANDARDS.md` |
| The shareable app package | `app\` |
| ReVA API documentation | `docs\reva-api\` |
| Open requests to IT (video, Teams auto-pull, CUI review) | `docs\it-requests\IT_REQUESTS.md` |
| Test transcripts (**non-sensitive only**) | `data\samples\` |

---

## Before You Start (per user)

**Set up once in the app:**
- Drop folder, plus any Teams download folder to watch
- Default transcript and summary folders, a Restricted folder, and a Failed folder (all inside the Re:Build OneDrive)
- Routing rules: title keyword, transcript folder, summary folder, AI allowed Y/N, optional ReVA instructions
- Your ReVA API key (saved encrypted for your Windows account only)

**Time to set up:** about 10 minutes
**Tools needed:** Windows 11, the Re:Build OneDrive synced, ReVA API access
**Run frequency:** continuous; starts automatically at login

---

## Quick Checklist

Before relying on it:
- [ ] Every routing folder is inside `OneDrive - Re Build`
- [ ] AI-restricted projects have a rule with **AI allowed = No**
- [ ] A test run with a non-sensitive transcript produced both files and a log entry
- [ ] You know where your Restricted folder is and who should have access to it

---

*If anything doesn't match this description, read MASTER_OPERATIONS_GUIDE.md or ask the owner.*
*This document was prepared with the assistance of secure AI tools.*
