# Meeting Summary with folder monitor: which is which

Two related things live here. the repository owner is the point of contact for both.

| | **Meeting Summary skill** | **Automated Meeting Transcriber** (folder monitor) |
|---|---|---|
| What it is | A Claude skill you run by hand in Claude chat | A small Windows app that watches a OneDrive folder and files a transcript plus summary automatically |
| AI used | Claude | ReVA (Re:Build's secure AI) |
| Sensitive meetings | **No.** Claude is not approved for some sensitive content | **Yes.** ReVA is approved; CUI/ITAR meetings go to a Restricted folder |
| Source in this folder | `skill\meeting-summary.zip` (rev 2.4) | `app\`, `scripts\`, `docs\package\` |
| Hand-out file | the skill zip | `release\AutomatedMeetingTranscriber-v<rev>-<date>.zip` (it already contains the skill under `app\extras\skill`) |
| Current revision | 2.4 | 1.3 |

## Folder map
- `app\` the program (engine, app window, installer, modules)
- `docs\package\` the Install Instructions page, full Guide, START HERE.cmd and screenshots that go into the zip
- `scripts\` `Build-SharePackage.ps1` (builds the zip), `Run-MockTest.ps1` (end-to-end test with made-up meetings), `make_samples.py`
- `data\samples\` made-up test transcripts only (never put real meetings here)
- `skill\` the Meeting Summary skill
- `release\` the latest zip to hand out
- `PROCESS_MAP.html`, `MISSION.md`, `README.md`, `MASTER_OPERATIONS_GUIDE.md`, `CHANGELOG.md` project documents

## To make a new release
1. Change the files in `app\` or `docs\package\`.
2. Bump `$script:MPVersion` and `$script:MPReleaseDate` in `app\modules\Common.ps1` and the `-Version` default in `scripts\Build-SharePackage.ps1`.
3. Run `scripts\Build-SharePackage.ps1`, then copy the zip from `data\output\share\` into `release\`.

This document was prepared with the assistance of secure AI tools.
