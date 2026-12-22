# Test samples: NON-SENSITIVE ONLY

Put only made-up or non-sensitive meeting transcripts here. Claude reads these files while building and testing the tool.

**Never put real sensitive, CUI or ITAR meetings in this folder.**

---

## Fictional test set (created 2026-12-02)

Everything below is **made up**: the people, the "Falcon" program, the numbers. The CUI/ITAR wording in the design review is invented only to trigger the flag. There's no real controlled information in any of these files.

| File | Format | What it tests | Expected result |
|---|---|---|---|
| `Weekly Staff Meeting-en-US.docx` | Teams-style Word transcript | Main path: .docx conversion, routing to a "Staff Meeting" rule, ReVA summary with action items | Transcript + summary saved to the staff meeting folders; original deleted |
| `Falcon Daily Standup-en-US.vtt` | Teams VTT captions | .vtt conversion, routing to a project rule, standup-style instructions (yesterday / today / blockers) | Saved to the Falcon standup folders |
| `Falcon Design Review-en-US.docx` | Teams-style Word transcript | CUI/ITAR flag (mentions a "CUI" marking and "ITAR-controlled") | Flagged by the local keyword scan **and** ReVA; saved to the **Restricted** folder; flag recorded in the log |
| `Second Shift Safety Huddle.txt` | Plain text, `[hh:mm:ss] Name: text` | .txt conversion; meeting with no matching rule | Saved to the **default** folders |
| `Atlas Line 3 Retrofit Daily Standup-en-US.docx` | Teams-style Word transcript | Project daily standup with risks and blockers | Routed to Stand Ups and Huddles with a standup-format summary |
| `Supplier Call Notes.txt` | Plain notes, no timestamps | Structure check should reject it | **STOP**: not processed, original kept, alert and log entry |

The Teams-style `.docx` layout is based on how Teams exports transcripts: title, date, duration, then a "Name   m:ss" line followed by what was said. Real exports may differ slightly, so test with one real, harmless Teams transcript before rolling it out.

Regenerate this set any time with `scripts\make_samples.py`.
