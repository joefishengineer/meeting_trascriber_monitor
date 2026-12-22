# MASTER_OPERATIONS_GUIDE
## Automated Meeting Transcriber
---

## Quick Summary

A background PowerShell engine watches the user's chosen folders. Each meeting file goes through: intake, conversion to a standard time-stamped transcript, local structure check and CUI/ITAR keyword scan, routing by meeting title, an optional ReVA call (check, title, CUI/ITAR, summary), and saving to the rule's folders or the Restricted folder. The original is deleted only after the saved files are confirmed. A separate management app (WPF) lets each user manage folders and rules and review the activity log.

**Time required:** under 5 minutes per text transcript, unattended; video depends on length and laptop speed (Phase 3)
**Tools needed:** Windows 11, PowerShell 5.1 (built in), Re:Build OneDrive (GCC High), ReVA API, Windows DPAPI encryption (key storage), Task Scheduler. Phase 3 adds ffmpeg and whisper.cpp.
**Run frequency:** continuous from login

> **Build status (2026-12-02):** Phase 1 engine built and tested in mock mode with the fictional samples. Live ReVA testing and the Phase 2 app are next.

---

## Using the app (Phase 2)

Open **Automated Meeting Transcriber** from the Start menu or desktop. Shortcuts are made by `app\Setup.cmd`; `app\Open Automated Meeting Transcriber.cmd` also works.
- **Turn on** (top right) starts the monitor in the background and sets it to start automatically at every sign-in (a scheduled task under your account, no admin rights). **Turn off** stops it and removes the automatic start.
- **Light mode / Dark mode** (top right) switches the theme. Dark is the default, and your choice is remembered.
- **Sharing with coworkers:** run `scripts\Build-SharePackage.ps1` and send the zip from `data\output\share\`. The zip shows only `START HERE.cmd`, `Install Instructions.html` (Re:Build-styled, with screenshots for getting the ReVA key) and an `app` folder. Coworkers unzip anywhere and double-click START HERE.cmd; it installs to `%LOCALAPPDATA%\ReBuild\AutomatedMeetingTranscriber`, adds shortcuts and opens the app, which asks for the key and offers to turn it on. Running START HERE from a newer zip updates the program and keeps their settings. (This project folder keeps its own `app\Setup.cmd` for the development install.)
- **Rules tab:** meeting types and where each one's transcripts and summaries go. Use "Test a meeting title" to check routing.
- **Activity tab:** what was processed; double-click a row to open its summary.
- **Settings tab:** watched folders, default, Restricted and Failed folders, ReVA model and key, notifications.
- **Save changes** checks everything first (folders must be inside the Re:Build OneDrive). If the monitor is running, the app offers to restart it so changes take effect.
- A monitor started by hand in a PowerShell window has to be closed from that window before **Turn on** can take over.

## Running Phase 1 from PowerShell (advanced)

All commands run from the `app\` folder in a normal PowerShell window. IT's policy (RemoteSigned) allows these local scripts.

1. **Save your ReVA key once:** `.\Set-ReVAKey.ps1` (hidden prompt; encrypted for your Windows account)
2. **Create your settings:** copy `config\config.example.json` to `config\config.json` and set your folders and rules. Every folder must be inside `OneDrive - Re Build`.
3. **Check the connection (no meeting data sent):** `.\Test-ReVAConnection.ps1 -SendTestPrompt`
4. **Dry run without calling ReVA:** `.\Start-MeetingProcessor.ps1 -Once -ReVAMode Mock`
5. **Run for real:** `.\Start-MeetingProcessor.ps1` (keeps watching until the window is closed; start-at-login comes with Phase 2 Setup)

**Testing:** `scripts\Run-MockTest.ps1` builds a throwaway folder set in `data\output\test-run`, runs the fictional samples through, and prints the results. Add `-Live` to send the *fictional* samples to ReVA with your saved key.

| Setting (`config.json`) | Meaning |
|---|---|
| `watchFolders` | Folders to watch (top level only) |
| `defaultTranscriptFolder` / `defaultSummaryFolder` | Where unmatched meetings go |
| `defaultAiAllowed`, `defaultInstructions` | AI switch and summary instructions for unmatched meetings (blank = built-in instructions) |
| `restrictedFolder` | Where CUI/ITAR-flagged meetings go |
| `failedFolder` | Optional; if blank, files that fail are left where they are |
| `rules[]` | `name`, `match` (title keywords, whole words), `transcriptFolder`, `summaryFolder`, `aiAllowed`, `meetingType` (General/Interview), `instructions` (custom sections / extra guidance), optional `model` |
| `defaultMeetingType` | General or Interview for unmatched meetings |

**Outputs (Meeting Summary skill v2.2 format):** `<subject>-<YYYYMMDD>-transcript.md` (header, talk-time table, one `[start–end] Speaker: text` line per turn) and `<subject>-<YYYYMMDD>-summary.html` (self-contained, Re:Build styled, skill sections). When a .docx and a .vtt of the same meeting are dropped together, the .docx supplies title and date, the .vtt supplies exact timings, and the extra copy is deleted.

**CUI/ITAR rule:** Restricted only for real markings or ReVA's judgment; mentions are logged and badged "mentioned only" (they still restrict when the rule has AI turned off).
| `reva` | `baseUrl`, `model`, `mode` (Live/Mock), `timeoutSec`, `retries`, `retryDelaySec`, `queueRetryMinutes` |
| `pollSeconds`, `minEntries`, `minChars`, `notifications` | Engine tuning |

**Where things are written:** activity log `app\logs\activity-log.csv` (metadata only); engine log `app\logs\engine.log`; skips and ReVA queue `app\queue\state.json`.

**Phase 1 test results (mock mode, 2026-12-02):** Teams-style .docx, .vtt and .txt converted correctly; routing by title (rule, project, default) correct; the "AI not allowed" rule skipped ReVA; the CUI/ITAR sample flagged by keyword scan and saved to Restricted; non-transcript and video files stopped with the original kept; second pass did not reprocess or re-alert; a personal OneDrive folder and the web-search model were both refused; with ReVA unavailable the file was queued and the original kept; Windows notification shown.

**Live ReVA test (Sonnet 5.5, fictional samples, 2026-12-02):** connection and key OK; 4 meetings summarized in about 6 seconds each (27 s for the whole set); summaries accurate, with correct owners and due dates; standup instructions followed; ReVA independently flagged the design review as CUI/ITAR, agreeing with the keyword scan; no unrelated knowledge-base content seen in the answers.

---

## Critical: Required Parameters

Asked by Setup or the management app, never hard-coded:

1. *"Which folder will you drop meeting files into?"* The main watched folder.
2. *"Does Teams download meetings somewhere else you want watched?"* Optional extra watched folders.
3. *"Where should transcripts and summaries go when no rule matches?"* Default folders.
4. *"Where should CUI/ITAR-flagged meetings go?"* Restricted folder. Its access should be limited.
5. *"Where should files that fail go, if moved?"* Failed folder (by default originals stay in place).
6. *"What meeting types do you want routed?"* Rules: title keyword, transcript folder, summary folder, AI allowed, ReVA instructions.
7. *"What's your ReVA API key?"* Saved by `Set-ReVAKey.ps1`, encrypted with Windows DPAPI so only that Windows account on that PC can read it (`%APPDATA%\ReBuild\MeetingProcessor\reva.key`). Never in plain text, never in the shared package.

**All folders must be inside `OneDrive - Re Build`.** The app blocks anything else, such as the personal `C:\Users\<name>\OneDrive`.

---

## Variable Mapping Table

| Parameter | Description | Data Source | Variable/Static | Update Frequency |
|---|---|---|---|---|
| `watchFolders[]` | Folders the engine monitors | Setup / Settings screen | Variable (per user) | Rarely |
| `defaultTranscriptFolder` | Destination when no rule matches | Settings | Variable | Rarely |
| `defaultSummaryFolder` | Destination when no rule matches | Settings | Variable | Rarely |
| `restrictedFolder` | Destination for CUI/ITAR-flagged meetings | Settings | Variable | Rarely |
| `failedFolder` | Optional holding area for failures | Settings | Variable | Rarely |
| `rules[].match` | Text the meeting title must contain (first match wins) | Rules screen | Variable | As meeting types change |
| `rules[].transcriptFolder` | Where that meeting type's transcript goes | Rules screen | Variable | As needed |
| `rules[].summaryFolder` | Where that meeting type's summary goes | Rules screen | Variable | As needed |
| `rules[].aiAllowed` | `false` = skip ReVA entirely (AI-restricted projects) | Rules screen | Variable | As needed |
| `rules[].revaInstructions` | Summary style for that meeting type | Rules screen | Variable | As needed |
| ReVA API key | Credential for ReVA | DPAPI-encrypted file per Windows user (`Set-ReVAKey.ps1`) | Variable (secret) | When rotated |
| ReVA endpoint / model | API address and options | `config.json` (shipped default) | Static | *TBD from ReVA docs* |
| CUI/ITAR keyword list | Markings for the local scan | `app\config\cui-itar-keywords.json` | Static, editable | When markings guidance changes |
| Retry policy | Number of ReVA retries and wait between them | `config.json` | Static | Rarely |
| Meeting date and title | Used in output file names | File name / file metadata, ReVA suggestion | Variable (per file) | Every run |

---

## Data Sources & How to Find Them

| Data | Location | How to Find |
|---|---|---|
| Teams transcript (.docx/.vtt) | Teams meeting → Recap → Transcript → Download | Lands in the browser's download folder; point a watch folder there or move it to the drop folder |
| Teams recording (.mp4), Phase 3 | Organizer's OneDrive `Recordings` folder (synced) | Add `OneDrive - Re Build\Recordings` as a watch folder |
| Teams transcripts via API, Phase 4 | Microsoft Graph (GCC High: graph.microsoft.us) | Needs IT/admin consent; see `docs\it-requests\` |
| ReVA API documentation | Requested from the ReVA team | Save to `docs\reva-api\` |
| User settings | `app\config\config.json` on each machine | Created by Setup; never shipped |
| Master log | `app\logs\` | Read by the Activity screen; opens in Excel |

---

## Architecture

```
app\
├─ Start-MeetingProcessor.ps1   Engine: FileSystemWatcher → pipeline below
├─ MeetingProcessor-App.ps1     WPF management app: Rules · Activity · Settings
├─ Setup.ps1                    First-run: launches app in setup mode, registers start-at-login task
└─ modules\
   ├─ Convert   file type → standard transcript (docx/vtt/txt/srt; Phase 3: ffmpeg + whisper.cpp)
   ├─ Validate  structure check (text, timestamps, minimum length)
   ├─ Route     meeting title → rule (first match wins, default fallback)
   ├─ CuiScan   keyword/marking scan; merges with ReVA's flag
   ├─ ReVA      API call, retries, queue
   └─ Log       append-only master log (metadata only) + Windows notifications
```

Processing flow: see the Process Map in `MISSION.md` and `PROCESS_MAP.html`.

**Standard transcript format (draft):**
```markdown
# Weekly Staff Meeting
**Date:** 2026-11-13 · **Source:** Weekly Staff Meeting-en-US.docx · **Duration:** 00:47:12

[00:00:05] **Speaker Name:** text…
[00:00:41] **Speaker Name:** text…
```

---

## Step-by-Step Procedure (engine)

### Step 1: Intake
1. The watcher fires on a new file in any watched folder.
2. It waits until the file size is stable and the file can be opened exclusively (OneDrive sync finished).
3. It ignores temporary and partial files (`~$*`, `*.tmp`, `*.partial`).

### Step 2: Convert
1. Pick a converter by content and extension: docx, vtt, srt, txt; video/audio in Phase 3.
2. Unsupported → STOP (original stays, alert, log).
3. Produce the standard transcript in memory.

### Step 3: Local checks
1. Structure check: text present, timestamps present, above minimum length. Fail → STOP.
2. Match the meeting title to a rule (first match wins; default if none).
3. CUI/ITAR keyword scan; record the reason *category* only.

### Step 4: ReVA (only if `aiAllowed`)
1. Send the transcript and the rule's instructions; request the validity verdict, title, CUI/ITAR flag and summary. *Request shape TBD from the ReVA docs.*
2. No response → retry; then queue in `app\queue\`, alert, log.
3. Verdict "not a meeting transcript" → STOP.
4. `aiAllowed = false` → skip; the title comes from the file name; no summary.

### Step 5: Save and finish
1. Flagged (by keyword scan or ReVA) → Restricted folder; otherwise the rule's transcript and summary folders.
2. Name the files `YYYY-MM-DD Meeting Title - Transcript.md` / `- Summary.md`; on a name clash add ` (2)`.
3. Confirm both files exist and aren't empty, **then** delete the original.
4. Write the log entry and show a Windows notification.

---

## Verification Checklist

- [ ] Saved transcript has a title, date and time stamps
- [ ] Summary present (unless AI not allowed)
- [ ] Files are in the folders set by the matched rule (or Restricted if flagged)
- [ ] Original deleted only after the above
- [ ] Log entry written with outcome, rule, destination, AI yes/no, flag reason category
- [ ] Log contains no meeting text

---

## Known Issues & Workarounds

### OneDrive "Files On-Demand" placeholders
**Problem:** a cloud-only placeholder file isn't fully on disk yet.
**Symptom:** conversion fails or reads an empty file.
**Solution:** the engine waits for a stable size and an exclusive lock; keep watch folders set to "Always keep on this device."

### Inconsistent meeting titles
**Problem:** routing relies on the meeting title in the file name.
**Symptom:** meetings land in the default folder.
**Solution:** use consistent Teams meeting names (for example "[Project] Standup"), or add a broader rule keyword.

### A real transcript fails conversion ("0 time-stamped entries")
**Problem:** the Teams export layout differs from what the converter expects.
**Solution:** the original is kept. Run `app\Show-TranscriptLayout.ps1 "<file>"`. It prints the layout with every letter masked (for example "Aaaaa Aaaaa   0:04"), which is safe to share for fixing the converter without exposing what was said.

### Whisper has no speaker names (Phase 3)
**Problem:** video transcription gives timestamps and text but not who spoke.
**Solution:** prefer the Teams transcript whenever one exists.

*More entries added during the build.*

---

## Recovery Instructions

- **Failed run:** the original is still in its folder. Fix the cause (see Activity), then move the file out and back in to retry.
- **ReVA outage:** files wait in `app\queue\` and are retried automatically; nothing is lost.
- **Bad settings:** delete `app\config\config.json` and rerun Setup. Rules have to be re-entered, so back up the file first.
- **Lost API key:** run Settings → ReVA key, or rerun Setup.
- **App folder lost:** reinstall the package; logs from before are gone unless OneDrive version history has them.

---

## File Structure

```
Automated Meeting Processor\
├── MISSION.md · README.md · MASTER_OPERATIONS_GUIDE.md · CHANGELOG.md
├── AI_PROJECT_STANDARDS.md
├── PROCESS_MAP.html              readable process map for review
├── app\                          shareable package (zip this folder)
│   ├── modules\                  Convert · Validate · Route · CuiScan · ReVA · Log
│   ├── config\                   config.example.json, cui-itar-keywords.json (user config.json created by Setup)
│   ├── logs\                     master activity log
│   ├── queue\                    waiting for ReVA
│   └── tools\                    Phase 3: whisper.cpp + ffmpeg
├── docs\
│   ├── reva-api\                 ReVA API documentation
│   └── it-requests\              IT_REQUESTS.md
├── data\
│   ├── samples\                  NON-SENSITIVE test transcripts only
│   ├── output\                   test results (safe to delete)
│   └── archive\
└── scripts\legacy\               retired versions
```

The template's `scheduled-tasks\` folder isn't used: no Claude scheduled tasks; Windows Task Scheduler starts the engine at login.

---

## Integration with Other Projects

- Outputs are plain Markdown, so other tools can index or search them (for example, a future project-status rollup that reads standup summaries).
- The master log can feed a later Power BI or Excel view of meeting volume and flags.

---

## Contact & Escalation

1. Check "Known Issues & Workarounds" above
2. Check `CHANGELOG.md` for recent changes
3. Contact the repository owner with: what you dropped (file type, not content), the time, and the Activity screen message

---

*Last updated: 2026-12-02*
*Created by: the repository owner, with Claude*
*This document was prepared with the assistance of secure AI tools.*
