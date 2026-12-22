# AI Project Standards
### How to structure, run, and maintain any project in this workspace

---

## Purpose

This document is the standard every project in this workspace follows. Any AI beginning work on a project here must read this document first, then read the project's own `MISSION.md` and `MASTER_OPERATIONS_GUIDE.md` before taking any action.

---

## The Mission Alignment Rule

Every project in this workspace has a `MISSION.md` file. It defines what the project does, who it serves, and what is explicitly out of scope.

**If you are asked to do anything that is not clearly aligned with the project's mission statement, stop and ask the user before proceeding.**

Do not interpret, assume, or work around a mission boundary. Ask. Examples that require checking:
- A task that seems to expand the project's scope
- A request that uses project infrastructure for a different purpose
- An instruction that conflicts with a stated "out of scope" item
- Anything that would change the core purpose of the project

The mission statement is not a suggestion. It is the north star.

---

## Required Project Structure

Every project must follow this folder structure exactly:

```
[project-name]/
├── MISSION.md                       ← What this project is, who it serves, what success looks like, what is out of scope
├── README.md                        ← Quick start — oriented toward a new human or AI picking this up cold
├── MASTER_OPERATIONS_GUIDE.md       ← Full reference — every process, credential, tool, and decision documented here
├── CHANGELOG.md                     ← Log of significant changes with date and description
├── data/
│   ├── [input/template files]       ← Source data and reusable templates (permanent)
│   ├── output/                      ← Generated/computed files — safe to delete and regenerate
│   └── archive/                     ← Irreplaceable source inputs — never delete (images, originals, signed docs, etc.)
├── scripts/
│   ├── [active scripts]             ← Only currently used scripts live here
│   └── legacy/                      ← Archived old scripts — do not delete without asking
├── logs/                            ← Operation logs, run history, errors, significant events
└── scheduled-tasks/                 ← Backup copies of any .claude scheduled task definitions
```

---

## File Responsibilities

### MISSION.md
The first file any AI reads. Contains:
- **What this project does** — one clear paragraph
- **Who it serves** — the intended audience or beneficiary
- **What success looks like** — measurable or observable outcomes
- **What is explicitly out of scope** — hard boundaries, no exceptions without user approval

### README.md
The quick-start guide. A new person or AI should be able to read this in two minutes and know what the project does and how to do the most common task. It points to `MASTER_OPERATIONS_GUIDE.md` for full detail.

### MASTER_OPERATIONS_GUIDE.md
The single source of truth. Everything needed to operate, maintain, recover, or hand off the project lives here. This includes:
- All credentials, IDs, URLs, and tool configurations
- Step-by-step process for every workflow
- Known limitations, workarounds, and plan/tier restrictions
- Error handling and troubleshooting
- Recovery instructions (what to do if starting from zero)

No critical information should live only in a README, a script comment, or a conversation — it belongs in MASTER.

### CHANGELOG.md
Any AI making significant changes to the project must log them here. Format:

```
## [YYYY-MM-DD] — Short description
- What changed
- Why it changed
- Any impact on existing processes
```

Significant changes include: process changes, new scripts, structural updates, credential changes, workaround discoveries, plan/tier changes with the service provider, and any change that affects how the next person picks up the project.

### data/
- Root of `data/` holds active input files and templates
- `data/output/` holds generated files — these are always safe to regenerate and can be deleted freely
- `data/archive/` holds irreplaceable originals. **Never delete files from archive without explicit user instruction.** This is where source images, signed documents, original inputs, and other one-of-a-kind assets live.

### scripts/legacy/
Old scripts are never deleted — they are moved here. A script in `legacy/` should not be run without first checking with the user, but it should be preserved as reference.

### logs/
Significant operations should be logged here in plain text or markdown. Logs help diagnose problems, audit what ran, and understand the history of the project without reading the full MASTER.

### scheduled-tasks/
If a project uses `.claude` scheduled tasks, a backup copy of each `SKILL.md` lives here. The live version runs from `C:\Users\7G0113897\.claude\scheduled-tasks\[task-name]\SKILL.md`. If that file is ever lost, it can be restored from here.

---

## Rules for AI Working on Any Project

1. **Read `MISSION.md` first.** Every time. No exceptions.
2. **Read `MASTER_OPERATIONS_GUIDE.md` before making changes.** Understand the existing system before touching it.
3. **Flag mission misalignment immediately.** If a request is outside the mission, stop and ask — do not proceed.
4. **Log significant changes to `CHANGELOG.md`.** If the next AI would need to know it happened, it goes in the changelog.
5. **Never delete from `data/archive/` or `scripts/legacy/` without explicit user instruction.**
6. **Keep `data/output/` clean.** These are generated files. Do not treat them as permanent.
7. **Do not over-engineer.** Add only what the current task requires. No speculative folders, files, or abstractions.
8. **Ask before expanding scope.** If completing a task would naturally lead to a larger change, flag it and ask rather than doing it silently.
9. **Prefer editing existing files over creating new ones.** File bloat degrades readability. Consolidate wherever possible.
10. **When in doubt, ask.** A two-second check is worth more than an hour of cleanup.

---

## Critical Implementation Standards

These standards apply across all projects and data types. They prevent common failures that are hard to diagnose.

### 1. Parameterized Processes
Any repeating process with variable inputs (occupancy, headcount, rates, counts, thresholds, etc.) must be designed to handle parameter variation:
- Identify all parameters upfront and document whether each changes monthly, seasonally, or remains static
- Create a **variable mapping table** at project start that documents:
  - Every input parameter and its source (user verbal, email, PDF, image, spreadsheet, calculated, etc.)
  - Whether each is static or variable
  - Update frequency (monthly, annual, on-demand, etc.)
  - This table becomes the single source of truth before writing procedures

**Example: Variable Mapping Template**
```
| Parameter | Description | Data Source | Static/Variable | Frequency |
|-----------|-------------|-------------|-----------------|-----------|
| Occupancy Count | Current user count | User provides | Variable | Monthly |
| Rate per Unit | Price charged | Contract document | Static | Annual |
| Billing Date | When bill sent | Email confirmation | Variable | Monthly |
| Calculation Result | Derived from above | Formula in spreadsheet | Variable | Monthly |
```

- Create a checklist question or template prompt to gather required parameters before execution (e.g., "How many campers are currently at the property?")
- Build parameters into formulas and logic rather than hardcoding values
- Document what changes and what stays the same in `MASTER_OPERATIONS_GUIDE.md`

### 2. Data Integrity Rules for Spreadsheets
When working with spreadsheet files:
- **Format consistency:** Review the spreadsheet's existing data format (dates, numbers, text) and match it for all new entries. Do not mix formats in the same column — this prevents calculation errors and pivot table failures.
  - **Example:** If Column D contains dates as TEXT "03/20/2026", don't add a row with datetime object. Use TEXT format consistently.
- **Entry placement:** New rows must be inserted immediately after the last data row with no gaps. This maintains data structure integrity.
  - **Example:** If data ends at Row 438, insert new entry at Row 439 (not Row 456). Gaps break pivot tables and sorting.
- **Preserve formatting when copying:** Use "copy row + paste row" rather than copy-paste-values to preserve both formulas AND formatting in adjacent cells.
  - **Example:** Copy entire Row 435 → Paste to Row 436. This preserves cell colors, borders, column widths, and formulas. Don't use Paste Special → Values.

### 3. Cloud/Network File Synchronization Workaround
When working with cloud-storage-mounted files (OneDrive, Google Drive, mounted network shares), file updates may not sync properly through the mount:
- Symptom: Changes appear to save but don't persist in the user's file. You read an old version the next time; user sees different content.
- Workaround: Upload the file to chat → make edits → save back to the specified folder location. Verify user confirms receipt.
- Document this in `MASTER_OPERATIONS_GUIDE.md` under "Known Issues and Workarounds"
- Always confirm with the user if sync failures occur

**Example Scenario:**
```
❌ Problem: Write to mounted path
   → File saved to /mnt/OneDrive/project/file.xlsx
   → Next read: File hasn't changed (cache/sync lag)
   → Changes invisible to user

✅ Solution: Chat upload pattern
   → User uploads actual file to chat
   → I download, edit, save back
   → File updated in user's location
   → User can verify immediately
```

---

## Testing & Validation Standards

Before declaring any process complete or ready for production use, follow this validation approach:

### Pre-Execution Checklist
- [ ] All parameters have been gathered from required sources (use variable mapping table as checklist)
- [ ] No assumptions made about data sources — everything verified with user
- [ ] Formulas spot-checked against source documents (e.g., power bill PDF matches spreadsheet calculation)
- [ ] Test with sample/non-critical data first if possible

### During Execution
- [ ] Log significant steps (what data was retrieved, what calculations were performed)
- [ ] Spot-check 2-3 key calculations against source documents
- [ ] Verify output format matches expectations (dates, numbers, column alignment)

### Post-Execution Verification
- [ ] User reviews output and confirms accuracy
- [ ] Any discrepancies flagged and logged in CHANGELOG
- [ ] If recurring process: compare current run to previous run for consistency (same format, similar amounts, reasonable deltas)

### For New Processes (First Run)
- [ ] Document actual vs. expected at each step
- [ ] Create a detailed log of execution (what happened, when, with what data)
- [ ] Save test output to `data/output/` for later comparison
- [ ] Ask user for sign-off: "Does this output match your expectations?"

### For Ongoing Processes
- [ ] Verify against last month's output (is trend reasonable?)
- [ ] Check for missing entries or data
- [ ] Confirm calculations are working (no broken formulas, no hardcoded values)

---

## Security Protocols

All projects must follow these security practices to protect data and prevent unauthorized access:

### Credential Management
- **Never hardcode credentials** — API keys, passwords, tokens, account numbers belong in user's secure storage, not in code
- **Never log credentials** — Don't write credentials to logs, even if debugging
- **Request credentials through proper channels** — User enters sensitive data themselves; never copy from emails or ask to paste in chat
- **Treat all authentication as temporary** — Assume tokens expire; don't cache them across sessions

### Data Handling
- **Classify data by sensitivity** — Know which files contain PII, financial data, health info, etc.
- **Don't mix projects** — Data from Project A never flows to Project B without explicit user approval
- **Clean up temporary files** — If you create temp files with sensitive data, delete them (not just "hide" them)
- **Be cautious with file uploads** — Verify source before processing files uploaded to chat; don't assume they're from the user

### File & Folder Safety
- **Verify file paths** — Don't save to unexpected locations without confirmation
- **Check before deleting** — Always confirm what's in `data/archive/` before any deletion
- **Preserve originals** — Source documents go to `data/archive/`; never modify originals
- **Isolate test data** — Test runs go to `data/output/`; keep separate from production

### Access & Permissions
- **Document what you can access** — If a project requires specific folder permissions, document in MASTER
- **Ask before expanding access** — Don't request elevated permissions silently; tell the user why
- **Assume least privilege** — Only access files and folders needed for the task

### Audit Trail
- **Log significant actions** — File modifications, data exports, external API calls
- **Include date/time and reason** — "2026-03-29: Exported customer list for mailbox migration"
- **Keep logs in `logs/` folder** — Helps diagnose issues and provides accountability

---

## Starting a New Project

When creating a new project in this workspace:

1. Create the folder structure above
2. Write `MISSION.md` — get explicit user approval before proceeding
3. Create `CHANGELOG.md` with an initial entry: `## [date] — Project initialized`
4. Create `README.md` with the quick-start skeleton
5. Create `MASTER_OPERATIONS_GUIDE.md` — populate as the project develops
6. Create empty `data/output/`, `data/archive/`, `scripts/legacy/`, `logs/`, `scheduled-tasks/` folders with a `.gitkeep` file so the structure is visible

Do not skip the mission statement. It is not optional. A project without a mission statement has no standard to work against, and the AI alignment rule cannot function without it.

---

