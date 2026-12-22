# MISSION
## Automated Meeting Transcriber
---

## What This Project Does

The Automated Meeting Transcriber is a small Windows app built in PowerShell. It watches folders for meeting files. When a transcript or recording arrives, it:

1. turns it into a standard time-stamped transcript on the laptop, with no AI involved
2. checks that the result is a real, usable transcript
3. scans it for CUI/ITAR markings
4. picks the destination folders from the meeting title using rules the user manages in the app
5. if the rule allows AI, sends it to **ReVA**, Re:Build's proprietary AI, to confirm it, title it and write a summary
6. saves the transcript and summary to the rule's folders (or to the Restricted folder if anything was flagged), deletes the original, and logs the run

Any failure stops processing and leaves the original untouched.

---

## Who It Serves

- **the repository owner first,** then Re:Build coworkers who record or transcribe meetings and want summaries filed automatically, without copy-pasting into an AI tool.
- **It handles sensitive meetings safely.** Only ReVA, which is approved for sensitive and CUI/ITAR information, ever sees meeting content. Projects that ban AI can be set to transcript-only.
- **Problem it solves:** transcripts pile up unprocessed in Downloads, summaries are inconsistent, and nothing records what was processed or whether it held export-controlled content.

---

## What Success Looks Like

- ✓ A summary is in the right folder **within 5 minutes** of dropping the file, with no manual steps (text transcripts; video takes longer)
- ✓ Output matches the `meeting-summary` skill: a timestamped `<subject>-<YYYYMMDD>-transcript.md` with a talk-time table, and a Re:Build-styled `<subject>-<YYYYMMDD>-summary.html` using the real meeting title
- ✓ Transcripts and summaries land in the folders set by that meeting's rule; unmatched meetings go to the default folders
- ✓ The original is deleted **only** after both checks pass and the saved files are confirmed; any failure stops and alerts the user
- ✓ Every run is recorded in the master log in the app folder: date, files, rule, destination, AI used yes/no, CUI/ITAR flag and reason category, outcome. **Metadata only, never meeting text.**
- ✓ Anything flagged as CUI/ITAR is saved to the Restricted folder and recorded in the log
- ✓ A coworker can install and configure it in about 10 minutes by choosing folders in the app, with no code edits

---

## Process Map

**For review, open `PROCESS_MAP.html`.** It shows the same flow split into readable stages, with plain-language notes. The diagram below is the master copy: when the workflow changes, edit this text and `PROCESS_MAP.html` together, and log the change in `CHANGELOG.md`.

```mermaid
flowchart TD
    subgraph Intake
        A1["[H] Drops file in drop folder"] --> A3
        A2["[S] File appears in Teams downloads / Recordings (Ph 3)"] --> A3
        A3["[S] Watcher detects file, waits for OneDrive sync"] --> D0{"[S] File type?"}
        D0 -- "video / audio (Ph 3)" --> A4["[S] ffmpeg + whisper.cpp transcribe locally"]
        D0 -- "docx / vtt / txt / srt" --> A5["[S] Extract text"]
        D0 -- unsupported --> F1
        A4 --> A6
        A5 --> A6["[S] Build time-stamped transcript"]
    end

    subgraph Checks
        A6 --> D1{"[S] Local check: text, timestamps, length OK?"}
        D1 -- No --> F1["STOP: keep original, alert, log"]
        D1 -- Yes --> A7["[S] Match meeting title to rule (or default)"]
        A7 --> A8["[S] Local CUI/ITAR keyword scan"]
        A8 --> D2{"[S] Rule allows AI?"}
    end

    subgraph Summarize
        D2 -- No --> N1["[S] Transcript only; title from file name"]
        D2 -- Yes --> X1["[X] ReVA: confirm transcript, title, CUI/ITAR check, summary"]
        X1 --> D3{"[S] ReVA responded?"}
        D3 -- No --> F2["Retry, then queue, alert, log"]
        D3 -- Yes --> D4{"[X] Valid meeting transcript?"}
        D4 -- No --> F1
    end

    subgraph Save
        N1 --> D5{"[S] CUI/ITAR flagged?"}
        D4 -- Yes --> D5
        D5 -- Yes --> S1["[S] Save to Restricted folder"]
        D5 -- No --> S2["[S] Transcript + summary to rule's folders"]
        S1 --> S3["[S] Confirm saved, delete original, master log, notify"]
        S2 --> S3
    end

    classDef human fill:#FFFFFF,stroke:#A17D24,stroke-width:2px,color:#1E2024
    classDef system fill:#F1F2F1,stroke:#8A8C8D,color:#1E2024
    classDef external fill:#333230,stroke:#333230,color:#FFFFFF
    classDef fail fill:#FFFFFF,stroke:#BF4242,stroke-width:2px,color:#1E2024
    classDef later fill:#FFFFFF,stroke:#8A8C8D,stroke-dasharray:5 4,color:#1E2024
    class A1 human
    class A3,D0,A5,A6,D1,A7,A8,D2,N1,D3,D5,S1,S2,S3 system
    class A2,A4 later
    class X1,D4 external
    class F1,F2 fail
```

**Legend:** gold outline = [H] Person · light grey = [S] System (local PowerShell, no AI) · slate = [X] ReVA (external AI) · red outline = stop/failure · dashed = later phase (needs IT). There are no [A] steps: Claude never takes part in a run.

### Managing the app

```mermaid
flowchart TD
    U1["[H] Opens Automated Meeting Transcriber app"] --> U2["[H] Chooses watched folders"]
    U2 --> U3["[H] Chooses Default, Restricted, Failed folders"]
    U3 --> U4["[H] Adds rules: title keyword, transcript folder, summary folder, AI allowed Y/N, ReVA instructions"]
    U4 --> U5{"[S] All folders inside Re:Build OneDrive?"}
    U5 -- No --> U6["Blocks save, explains why"]
    U6 --> U3
    U5 -- Yes --> U7["[S] Saves config.json, ReVA key encrypted for this user, start at login"]
    U7 --> U8["[H] Activity screen: log, failures, flags"]

    classDef human fill:#FFFFFF,stroke:#A17D24,stroke-width:2px,color:#1E2024
    classDef system fill:#F1F2F1,stroke:#8A8C8D,color:#1E2024
    classDef fail fill:#FFFFFF,stroke:#BF4242,stroke-width:2px,color:#1E2024
    class U1,U2,U3,U4,U8 human
    class U5,U7 system
    class U6 fail
```

---

## Phases

| Phase | Scope | Status |
|---|---|---|
| 1 · Core engine | Watcher, text formats (docx/vtt/txt/srt), checks, routing from config, CUI/ITAR keyword scan, ReVA call, Restricted folder, master log, notifications | Built, mock-tested 2026-12-02; live ReVA test next |
| 2 · Management app | WPF app (Rules · Activity · Settings), Setup for coworkers, check that folders are inside Re:Build OneDrive | Done 2026-12-02: app, Turn on with start at sign-in, light/dark mode, Setup, share package |
| 3 · Video / audio | ffmpeg + whisper.cpp local transcription, watching the Teams Recordings folder | **Needs IT approval** |
| 4 · Teams auto-pull | Fetch transcripts directly from Teams through Microsoft Graph (GCC High) | **Needs IT approval** |

---

## What Is Explicitly Out of Scope

- **Claude or any non-ReVA AI processing meeting content.** Claude builds and tests the tool with non-sensitive samples only.
- Sending AI-restricted projects to ReVA. The "AI allowed = No" rule always wins.
- Saving outputs outside the Re:Build OneDrive (GCC High), including personal OneDrive folders
- Recording meeting text in the log
- Treating the CUI/ITAR check as a compliance control. It's a helpful flag; the user stays responsible.
- Power BI, Electron or other packaged installers; SharePoint-direct triggers
- Per-user code edits. Everyone runs the same reviewed package and configures it in the app.
- Speaker identification for video transcriptions (Whisper doesn't know who's talking; it needs tools outside this scope)
- Mac or Linux

---

*Last updated: 2026-12-02*
*This document was prepared with the assistance of secure AI tools.*
