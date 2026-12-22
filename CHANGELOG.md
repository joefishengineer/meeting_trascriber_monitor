# CHANGELOG
## Automated Meeting Processor

Document all significant changes here. A new AI picking this up should be able to read this and understand what evolved and why.

Format:
```
## [YYYY-MM-DD] — Short description
- What changed
- Why it changed
- Any impact on existing processes
```

---

## [2026-12-02] — Project initialized (design only)
- Created the project structure per AI_PROJECT_STANDARDS.md: app\ (modules, config, logs, queue, tools), docs\ (reva-api, it-requests), data\ (samples, output, archive), scripts\legacy
- Wrote MISSION.md, README.md and MASTER_OPERATIONS_GUIDE.md, plus PROCESS_MAP.html for readable review
- Left out `scheduled-tasks\`: no Claude scheduled tasks; Windows Task Scheduler starts the engine
- Key design decisions:
  - PowerShell engine and WPF management app; no Electron, nothing to install
  - Claude never processes real meetings; ReVA is the only AI and is approved for sensitive and CUI/ITAR information
  - Any input format; original deleted only after local and ReVA checks pass and the saved files are confirmed; otherwise stop and alert
  - Routing rules by meeting title, with separate transcript and summary folders and an "AI allowed" switch for projects that ban AI
  - Local CUI/ITAR keyword scan plus ReVA check; flagged meetings go to the Restricted folder; the log records metadata only
  - All folders must be inside the Re:Build OneDrive (GCC High)
  - Phases 3 (whisper.cpp video) and 4 (Graph Teams auto-pull) need IT approval
- Waiting on: ReVA API documentation, a non-sensitive sample transcript, IT responses

---

## [2026-12-02] — ReVA connection confirmed, default model chosen
- ReVA identified as Open WebUI v0.8.10 (public /api/config); standard OpenAI-compatible API, no internal docs needed
- the owner's API key tested against /api/models; model list recorded in docs\reva-api\REVA_API_NOTES.md
- **Default model: `us-gov.anthropic.claude-sonnet-5-5` (Sonnet 5.5)**, chosen by the owner; Opus 5.5 available per rule
- App must block the web-search model (labeled no ITAR/CUI) and the knowledge-base models
- Impact: ReVA is no longer a blocker; Phase 1 waits only on a non-sensitive sample transcript

---

## [2026-12-02] — Fictional test transcripts added
- No real non-sensitive transcript was available, so Claude generated five fictional samples in data\samples (docx, vtt, txt, a CUI/ITAR flag case, and one that should fail the structure check)
- Generator saved as scripts\make_samples.py (Python standard library only; used for test data, not part of the app)
- Impact: Phase 1 can start. Validate against one real, harmless Teams export before rollout.

---

## [2026-12-02] — Phase 1 engine built and mock-tested
- Added app\Start-MeetingProcessor.ps1 (engine), Set-ReVAKey.ps1, Test-ReVAConnection.ps1
- Added modules: Common (settings, folder guard, logging, notifications, run state), Convert (.docx/.vtt/.srt/.txt), Validate, Route, CuiScan, ReVA (Open WebUI API + mock mode), Pipeline
- Added config\config.example.json and config\cui-itar-keywords.json; scripts\Run-MockTest.ps1
- Change from the design: the ReVA key is stored as a DPAPI-encrypted file per Windows user instead of Credential Manager. It's equally private to the user, and PowerShell 5.1 has built-in support with no extra modules.
- The engine polls watch folders every 15 s instead of using file-change events (more reliable with OneDrive sync)
- Mock test: all cases passed (see "Running Phase 1" in MASTER_OPERATIONS_GUIDE.md)
- Not yet done: live ReVA call, the owner's real config.json, start at login (Phase 2 Setup), check against a real Teams export

---

## [2026-12-02] — Live ReVA test passed
- the owner saved his key with Set-ReVAKey.ps1; Test-ReVAConnection confirmed Sonnet 5.5 is available and answered the test prompt
- Live run with the fictional samples: all cases matched the mock results; summaries accurate; ReVA's CUI/ITAR flag agreed with the keyword scan
- Fix: the CUI/ITAR flag line now lists each source separately ("keyword scan: ...; ReVA: ...") instead of a merged list with duplicates
- Remaining before daily use: the owner's own config.json, a check against a real Teams export, Phase 2 (app + Setup with start at login)

---

## [2026-12-02] — the owner's real settings, whole-word routing, layout diagnostic
- Created app\config\config.json: watch folder `OneDrive - Re Build\Meetings`; rules for ELT Meetings, One on One Discussions, Process Systems and Stand Ups and Huddles, each with its own Transcripts and Summaries subfolders; unmatched meetings go to `Meetings\_Unsorted`, flagged ones to `Meetings\_Restricted`
- Standup and one-on-one rules have their own summary instructions
- Fix: rule keywords now match whole words, so "ELT" no longer matches "Belt" or "Melt"; an optional plural is accepted ("Standup" also matches "Standups")
- Fix: Start-MeetingProcessor.ps1 and Test-ReVAConnection.ps1 failed when run without -ConfigPath ($PSScriptRoot is empty in parameter defaults in PowerShell 5.1)
- Added app\Show-TranscriptLayout.ps1: shows a transcript's layout with every letter masked, so format problems can be diagnosed without exposing content
- Added a fictional "Atlas Line 3 Retrofit Daily Standup" sample; live test in the real Meetings folder routed it correctly to Stand Ups and Huddles

---

## [2026-12-02] — First real meeting; output now matches the Meeting Summary skill (HTML)
- **Output follows the owner's `meeting-summary` skill (v2.2).** The tool now automates that skill:
  - Transcript `.md` in the skill format: `# Transcript:` header, Date / Duration / Source / Speakers / Timestamps, a **Talk time** table, and one `[start–end] Speaker: text` line per turn. ALL CAPS names become Title Case; same-speaker caption cues within 3 s are merged; talk time is summed from cue durations
  - Summary is now a **self-contained `.html`** (no external links) with the skill's sections: General (Overview, Key Discussion Points, Decisions, Action Items table, Follow-up, Risks box, Next Steps, custom sections) or Interview (8 sections). Styled to the Re:Build brand: Arial, gold accents, slate table headers, red only for the CUI/ITAR flag
  - File names follow skill 5c: `<subject>-<YYYYMMDD>-transcript.md` and `<subject>-<YYYYMMDD>-summary.html`
  - ReVA now returns the section content as JSON; Render.ps1 builds the HTML, so the layout is identical every time
  - New rule settings: `meetingType` (General / Interview) and `defaultMeetingType`; `instructions` now means custom sections or extra guidance
- **Real Teams .docx header handled:** line 1 is `<title>-YYYYMMDD_HHMMSSUTC-Meeting Recording`, line 2 is a UTC date. Title and date are now taken correctly, with the UTC stamp converted to the local date
- **CUI/ITAR flag (the owner's decision):** only real markings ("CUI//", "ITAR-controlled", distribution statements, etc.) or ReVA's judgment send a meeting to Restricted. Plain mentions of ITAR/CUI are logged (new `Mentions` column) and shown as a "mentioned only" badge. For AI-not-allowed rules, mentions still restrict. ReVA's prompt was tightened to separate *discussing* ITAR from *containing* controlled data
- **Duplicates (the owner's decision):** when the same meeting arrives as .docx and .vtt, the Word file is processed (using the .vtt's exact timings if present) and the extra copy is deleted and logged as `Duplicate`
- The engine's one-copy lock is now per settings file, so tests can run while the monitor is running
- The activity log gained a `Mentions` column; the old log was kept as `activity-log-before-<date>.csv`
- Real-meeting test (non-sensitive, the owner approved review): 42m 20s and 2 speakers converted correctly; the summary was accurate; not restricted; the .vtt copy was removed as a duplicate

---

## [2026-12-02] — Phase 2: management app
- Added `app\MeetingProcessor-App.ps1` (WPF, built into Windows, nothing to install) and the launcher `app\Open Meeting Processor.cmd`
  - **Rules:** add, edit, delete and reorder rules; title keywords, transcript and summary folders (folder pickers), meeting type, ReVA model, AI allowed, custom sections; a "Test a meeting title" box shows which rule would catch a title
  - **Activity:** the activity log, newest first, with "problems only" filter; open the summary, transcript or folder; auto-refreshes
  - **Settings:** watched folders, default folders and type, Restricted and Failed folders, default model, ReVA key (hidden entry, DPAPI-encrypted), Test connection (no meeting data), notifications
  - **Header:** monitor status, plus Start/Stop to run the monitor hidden in the background
- Every save is checked with the engine's own rules (`Get-MPConfig`) before it's written, so folders outside the Re:Build OneDrive or disallowed models are refused with a clear message. Paths are saved as `%OneDriveCommercial%\...` so the settings carry over between users
- First run (no config.json): opens on Settings with suggested folders and a short welcome
- `-SelfTest` switch builds the window off-screen and round-trips the settings through the engine's validation; passed (52/52 controls, 4 rules)
- Not done yet: start at login, Setup and shortcut for coworkers

---

## [2026-12-02] — One-button monitor with start at sign-in; light/dark mode; coworker Setup
- **Turn on / Turn off** (app header): "Turn on" registers a Windows scheduled task under the user's own account (standard rights, no admin) with a sign-in trigger, no time limit, battery-friendly settings and restart on failure, then starts the monitor hidden right away. It keeps working after restarts. "Turn off" stops it and removes the task. Status shows on / running in a PowerShell window / set but not running / off. After a save, the app offers to restart the monitor
- **Light/dark mode** button; **dark is the default**; the choice is remembered per user (`%APPDATA%\ReBuild\MeetingProcessor\app-settings.json`). Re:Build palette only, with gold as the accent in both modes; themed drop-downs, lists, tabs and grid
- **Setup.cmd / Setup.ps1:** unblocks the files and creates "Meeting Processor" shortcuts in the Start menu and on the desktop, then opens the app
- **scripts\Build-SharePackage.ps1:** builds `data\output\share\MeetingProcessor-<date>.zip` without config.json, logs, queue or state, plus a READ-ME-FIRST.txt
- Tests: app self-test passed (53/53 controls, theme switch, settings round-trip); sign-in task registered, started, stopped and removed on a test settings copy without admin; share package checked to exclude personal files; Setup created both shortcuts

---

## [2026-12-02] — Version 1.0 end-user package
- `scripts\Build-SharePackage.ps1` now builds one zip, `data\output\share\MeetingProcessor-v1.0-<date>.zip`, with a single `MeetingProcessor\` folder: the app, `README.html` (full Re:Build-styled guide: one-time setup with copy-paste commands for the ReVA key, connection test, rules, Turn on, troubleshooting, command reference, uninstall, what's stored where), `READ ME FIRST.txt`, `PROCESS_MAP.html`, and `samples\` (made-up transcripts only). No config.json, logs, queue or key
- Guide sources live in `docs\package\`; edit there and rebuild
- **Fix:** `Setup.cmd` now unblocks the files with a PowerShell *command* before running any script. Files extracted from a downloaded zip carry the internet mark, and the machine policy (RemoteSigned) blocked `Setup.ps1` itself, so the old Setup would have failed on a coworker's PC
- `PROCESS_MAP.html` updated to v1.0 behavior: HTML summary and skill file names, markings versus mentions, duplicate handling, Turn on with start at sign-in, phases 1 and 2 done
- New-user test: extracted the zip, marked every file as downloaded, confirmed scripts were blocked, ran Setup's unblock step (0 files still marked), scripts ran, and the app self-test passed on a first run from the package

---

## [2026-12-09] — Rev 1.1: dark/light summaries, revision numbers, point of contact, ITAR false positive fixed
- **False positive:** "1 on 1 AI Ladder and Enablemet" was sent to Restricted by the *local keyword scan* (ReVA did not flag it). Sonya said "not everything is export controlled" and "this pen is subject to the EAR", and those phrases were classed as markings. The keyword list (rev 1.1) now treats phrases people say in conversation as **mentions**, and keeps as **markings** only formal document text: CUI//, CONTROLLED//, the Arms Export Control Act warning statement, 22/15 CFR citations, "USML Category <roman numeral>", ECCN codes, distribution statements, NOFORN/FOUO. ReVA still judges whether controlled content is present. Mentions still restrict when a rule has AI off
- The meeting was reprocessed from its transcript: saved to One on One Discussions, "ITAR mentioned only", and ReVA agreed it contains no controlled content. The two old copies are still in `_Restricted`, waiting for the owner's OK to delete
- The converter can read its own transcript .md (renamed to .txt) so a meeting can be reprocessed when the original is gone
- **Summary HTML:** Light/Dark toggle in the header, **dark by default**, choice remembered in the browser, always light when printed
- **Revision and point of contact:** `$script:MPVersion = '1.1'` and `$script:MPContact = 'the repository owner'` in Common.ps1, shown in the app header and footer, the engine log, every summary footer, all script headers, README.html (new "Help and point of contact" section), READ ME FIRST.txt and PROCESS_MAP.html. The package is now `MeetingProcessor-v1.1-<date>.zip`
- **Meeting Summary skill → rev 2.3** (`Skills\meeting-summary.zip`; old version kept as `meeting-summary-rev2.2-backup.zip`): metadata version 2.3 and contact, a revision/point-of-contact line at the top, footer text with the revision and contact, and a header in `scripts\vtt_to_md.py`. It still has to be re-uploaded wherever the skill is installed
- **Zip fix:** both zips are now built with forward-slash paths (PowerShell 5.1's Compress-Archive writes backslashes, which claude.ai and some tools mis-read)
- Tests: mock suite passed; app self-test passed; new keyword rules on the 1-on-1 found mentions only; live reprocess OK; summary opens dark and toggles both ways; package extracts to a single MeetingProcessor folder

---

## [2026-12-16] — Rev 1.2: renamed to "Automated Meeting Transcriber" (visible names only)
- **Why:** the owner also has the original, manual "Meeting Transcriber"; this automated version needed its own name, and coworkers already call it "the meeting transcriber"
- **Changed (what people see):** app window title and header, message-box titles, notifications, engine log start line, summary footer, Start-menu and desktop shortcuts (now "Automated Meeting Transcriber"; Setup removes the old "Meeting Processor" shortcuts), launcher `Open Automated Meeting Transcriber.cmd`, README.html guide, READ ME FIRST.txt, PROCESS_MAP.html, script headers, the example settings, and the project's README/MISSION/MASTER/IT-requests titles
- **Package:** now `AutomatedMeetingTranscriber-v<rev>-<date>.zip`, containing one `AutomatedMeetingTranscriber\` folder (the guide's commands use `Documents\AutomatedMeetingTranscriber`). The builder also clears old-named zips and its old staging folder
- **Deliberately unchanged (internal, so nothing running breaks):** the project folder name, the sign-in task name `ReBuild Meeting Processor`, the key and preferences folder `%APPDATA%\ReBuild\MeetingProcessor`, the one-copy lock name, and the script file names (`Start-MeetingProcessor.ps1`, `MeetingProcessor-App.ps1`)
- **Rev 1.2 (2026-12-16)** in Common.ps1 and every header; **Meeting Summary skill rev 2.4** (names the new tool; 2.3 kept as `meeting-summary-rev2.3-backup.zip` in Skills; the skill still has to be re-uploaded where installed)
- Tests: ASCII check, app self-test (54/54 controls), full mock suite, summary footer and engine log show the new name, Setup migrated the shortcuts on the owner's PC with the sign-in task intact, package extracted and self-tested as a new user (no personal files, no backslash paths, unblock step clears all marks), process map diagram code checked (rendering could not be viewed; the preview server would not start)
- Found while checking: the zips the owner shared in Teams chats (`Meeting Transcriber*.zip`, Dec 2 to Dec 14) and `Automate Meeting Transcriber.zip` are a Dec 2 snapshot of the whole project (no revision number; includes his config.json, activity log and a real meeting's test outputs). They are not the clean package; the clean package is the one to send. Nothing was deleted

---
## [2026-12-16] — Rev 1.3: one-click install, 3-item package, "Install Instructions" page
- **Why:** a coworker found the package had too many files and too complicated a setup
- **Package now shows 3 items:** `START HERE.cmd`, `Install Instructions.html`, and `app\` (everything else, including `app\extras\` with the full Guide, process map, samples and the Meeting Summary skill)
- **START HERE.cmd** clears the "downloaded" mark, then runs `app\Install.ps1`: copies the program to `%LOCALAPPDATA%\ReBuild\AutomatedMeetingTranscriber` (no need to place any folder in OneDrive), adds Start-menu and desktop shortcuts, and opens the app. Running it from a newer zip updates the program and never overwrites settings, logs or queue; a running monitor is stopped and restarted; an older install's sign-in task is replaced
- **App first run:** welcome, then the ReVA key dialog, then one question ("Save and turn on now?"). Folders are prefilled; until rules are added everything is filed in `Meetings\_Unsorted`
- **Install Instructions.html** (replaces the README): Re:Build style, dark by default with a light toggle, AI-assistance footer, and screenshots for getting the ReVA key (Settings, Account, API keys, Show, Create API Key, copy). Notes that ReVA keeps the key, so it can be copied again later. Screenshots are cropped (other chat titles removed) with the click targets outlined, and are built into the page as data URIs so it stays one file. Sources are in `docs\package\images\`
- The in-app key dialog and the full Guide use the same wording. Revision is 1.3
- Development install unchanged: this project folder keeps `app\Setup.cmd`; the package excludes Setup and the launcher
- Tests: install and update run on a temp folder as a coworker would (files marked as downloaded, unblock step, install, update keeps settings and refreshes the program); installed app self-test passed; page images decode to the exact source screenshots; HTML tags balance. NOT done: viewing the page rendered (headless Edge would not produce a screenshot here) and clicking through the app's first-run dialogs; the screenshot for the "Create API Key" step was not available, so that step is text only

---
## [2026-12-21] — Clean copy made in Skills\Meeting Summary with folder monitor
- the owner created that folder to hold everything for "the skill with folder monitoring". A clean **copy** (not a move) was made there: app, docs, scripts, process map, project docs, fictional samples, the Meeting Summary skill (rev 2.4) in `skill\`, and an empty-until-release `release\` with the v1.3 zip. Left out: settings (config.json), logs, queue, test outputs, the Dec 2 snapshot zip and the old `share` folder
- Added `WHICH IS WHICH.md` there (skill vs folder monitor, folder map, how to make a release)
- `Build-SharePackage.ps1` now looks for `skill\meeting-summary.zip` inside the project first, then the old `Skills\` location, so it works from either folder
- Proof: the package built from the new folder has the same 26-file list as the one built here and contains no personal files
- This development folder stays the live install (the sign-in task, shortcuts and settings point here). Nothing was deleted

---
## [2026-12-21] — Moved to Skills\Meeting Summary with folder monitor (live)
- This folder is now the **live install and the development home**. Settings (config.json), activity log and queue state were copied over; Setup.cmd re-pointed the Start-menu and desktop shortcuts; the sign-in task `ReBuild Meeting Processor` was re-registered with the same settings to run the engine from here, and started
- Tested after the move: the monitor processed a made-up standup end to end in about 16 seconds from this folder (test outputs removed)
- The old folder was renamed `Automated Meeting Processor (retired 2026-12-21)` (not deleted); nothing runs from it. Its changelog and history up to this point are copied here
- The earlier "clean copy" entry above describes how this folder was first filled

---
## Template for Future Entries

```
## [YYYY-MM-DD] — [Short description of change]
- What changed (specific file, process, or procedure)
- Why it changed (bug fix, improvement, user request, etc.)
- Any impact on existing processes (breaking changes, new requirements, etc.)
```
