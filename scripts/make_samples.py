"""Generate FICTIONAL test transcripts for the Automated Meeting Transcriber.
Usage: py -I make_samples.py <output folder>
Standard library only (zipfile builds the .docx)."""
import sys, os, zipfile
from xml.sax.saxutils import escape

OUT = sys.argv[1]

# ---------------------------------------------------------------- helpers
def mmss(sec):
    m, s = divmod(sec, 60)
    h, m = divmod(m, 60)
    return f"{h}:{m:02d}:{s:02d}" if h else f"{m}:{s:02d}"

def hms_ms(sec):
    h, r = divmod(sec, 3600); m, s = divmod(r, 60)
    return f"{h:02d}:{m:02d}:{s:02d}.000"

def write_docx(path, paragraphs):
    ct = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '</Types>')
    rels = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
            '</Relationships>')
    body = "".join(
        f'<w:p><w:r>{"<w:rPr><w:b/></w:rPr>" if bold else ""}<w:t xml:space="preserve">{escape(text)}</w:t></w:r></w:p>'
        for text, bold in paragraphs)
    doc = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
           '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
           f'<w:body>{body}<w:sectPr/></w:body></w:document>')
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", ct)
        z.writestr("_rels/.rels", rels)
        z.writestr("word/document.xml", doc)

def teams_docx(path, title, when, turns):
    """Mimics the Teams 'Download as .docx' layout: title, date, duration,
    'X started transcription', then 'Name   m:ss' line + text paragraph per turn."""
    dur = turns[-1][0] + 20
    m, s = divmod(dur, 60)
    paras = [(title, True), (when, False), (f"{m}m {s}s", False), ("", False),
             (f"{turns[0][1]} started transcription", False), ("", False)]
    for t, name, text in turns:
        paras.append((f"{name}   {mmss(t)}", False))
        paras.append((text, False))
        paras.append(("", False))
    paras.append((f"{turns[0][1]} stopped transcription", False))
    write_docx(path, paras)

def teams_vtt(path, turns):
    lines = ["WEBVTT", ""]
    for i, (t, name, text) in enumerate(turns):
        end = turns[i + 1][0] if i + 1 < len(turns) else t + 12
        lines += [f"{hms_ms(t)} --> {hms_ms(end)}", f"<v {name}>{text}</v>", ""]
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

# ---------------------------------------------------------------- 1. staff meeting (.docx)
staff = [
 (4,   "Maria Lopez", "Morning everyone, let's get started. We've got safety, the November numbers, the open maintenance tech role, and the holiday schedule. Dev, you want to kick off with safety?"),
 (19,  "Dev Patel", "Sure. No recordable injuries this week. We had one near miss on second shift at the press brake. A guard interlock was bypassed with a zip tie. Nobody was hurt, but it's a big deal. We removed it, retrained the crew, and we're adding the interlock check to the start-of-shift checklist."),
 (52,  "Maria Lopez", "Good catch, and thanks for jumping on it. Can we get that checklist change out to all three shifts by Friday?"),
 (60,  "Dev Patel", "Yes, I'll own that. Friday."),
 (66,  "Karen Brooks", "On numbers, November on-time delivery came in at 91 percent. Target is 95. Most of the misses trace back to the powder coat line being down two days waiting on a replacement heater element."),
 (88,  "Tom Nguyen", "That part is a six-week lead time now. I'd like to keep one spare on the shelf. It's about eighteen hundred dollars."),
 (98,  "Maria Lopez", "That's an easy yes given what two days of downtime cost us. Tom, go ahead and order the spare."),
 (106, "Tom Nguyen", "Will do. I'll get the PO in today."),
 (111, "Karen Brooks", "Scrap is down to 2.1 percent from 2.8 last month. The new fixture on cell four is clearly helping."),
 (124, "Maria Lopez", "Nice. Let's call that out at the all-hands. Next, the maintenance tech opening. Alicia?"),
 (131, "Alicia Grant", "We've interviewed three candidates. Two are strong. I'd like Tom and Dev to do second interviews next week so we can make an offer before the holidays."),
 (146, "Dev Patel", "Tuesday or Wednesday afternoon works for me."),
 (150, "Tom Nguyen", "Same. Wednesday is better."),
 (154, "Alicia Grant", "Great, I'll schedule both for Wednesday afternoon."),
 (160, "Maria Lopez", "Last item, the holiday schedule. We're running a skeleton crew between Christmas and New Year. Supervisors, please confirm your coverage plans with Alicia by December 10."),
 (176, "Karen Brooks", "Do we know yet whether the customer pull-ins for January will affect that?"),
 (183, "Maria Lopez", "Not yet. I have a call with the customer Thursday. I'll update everyone by Friday. If the pull-ins happen, we may need a partial shift on the 29th and 30th."),
 (199, "Alicia Grant", "Then I'll hold off finalizing coverage until Friday."),
 (205, "Maria Lopez", "Perfect. Quick recap: Dev updates the checklist by Friday, Tom orders the spare heater element today, Alicia sets up interviews for Wednesday, supervisors send coverage plans by the 10th, and I'll report back on the customer pull-ins Friday. Anything else? OK, thanks everyone."),
]
teams_docx(os.path.join(OUT, "Weekly Staff Meeting-en-US.docx"), "Weekly Staff Meeting",
           "November 13, 2026, 9:00AM", staff)

# ---------------------------------------------------------------- 2. project standup (.vtt)
standup = [
 (3,   "Sam Ortiz", "Morning. Quick round for Falcon. Priya, go ahead."),
 (8,   "Priya Shah", "Yesterday I finished the weld fixture drawings for the bracket assembly. Today I'm reviewing them with quality. No blockers."),
 (21,  "Sam Ortiz", "Great. Ben?"),
 (24,  "Ben Carter", "Yesterday I ran the first ten trial parts on the new laser program. Two had burrs on the inside radius. Today I'm adjusting the lead-in and rerunning. My blocker is that we're low on the 11-gauge sheet. We have maybe two days left."),
 (45,  "Sam Ortiz", "I'll call purchasing right after this about the 11-gauge. Lena?"),
 (51,  "Lena Fischer", "Yesterday I updated the routing in the ERP for the new part numbers. Today I'm building the inspection plan. I'm waiting on Priya's final drawings before I can lock the inspection points."),
 (68,  "Priya Shah", "I'll send them to you by noon after the quality review."),
 (73,  "Sam Ortiz", "Good. So the actions are: I chase the 11-gauge sheet, Priya sends final drawings to Lena by noon, and Ben reruns the trial parts. We're still on track for the first-article build next Thursday. Thanks all."),
]
teams_vtt(os.path.join(OUT, "Falcon Daily Standup-en-US.vtt"), standup)

# ---------------------------------------------------------------- 3. CUI/ITAR flag test (.docx)
review = [
 (5,   "Sam Ortiz", "Thanks for joining the Falcon design review. Before we start, a reminder that the customer drawing package for this program is marked CUI, so keep it on the program SharePoint site only. Don't email it."),
 (24,  "Priya Shah", "Understood. Also, the customer confirmed last week that the bracket assembly is ITAR-controlled, so only US persons on the program team should get access to the models."),
 (41,  "Lena Fischer", "I'll double-check the access list on the program folder today and remove the two contractors who aren't cleared."),
 (52,  "Sam Ortiz", "Thanks, Lena. On the design itself, the main open item is the weld sequence. Priya, where are we?"),
 (60,  "Priya Shah", "We're going with the revised sequence that reduces distortion. Quality signed off this morning."),
 (70,  "Ben Carter", "That works for the shop floor. I'll update the work instruction once the drawing revision is released."),
 (80,  "Sam Ortiz", "Good. Decision: we go with the revised weld sequence. Actions: Lena verifies folder access today, Priya releases the drawing revision by Wednesday, Ben updates the work instruction after release. Thanks everyone."),
]
teams_docx(os.path.join(OUT, "Falcon Design Review-en-US.docx"), "Falcon Design Review",
           "November 18, 2026, 1:00PM", review)

# ---------------------------------------------------------------- 4. plain-text transcript (.txt)
huddle = [
 (2,  "Dev Patel", "Alright, quick safety huddle before shift. Two things today: forklift traffic by dock three, and hearing protection in the grinding area."),
 (14, "Rosa Diaz", "The new floor markings at dock three are down. Please stay inside the walkways. Forklifts have the right of way there now."),
 (27, "Dev Patel", "And in grinding, we saw people without ear protection twice this week. Plugs are at the station by the door. They're required past the yellow line, no exceptions."),
 (41, "Marcus Hill", "Can we get more of the foam plugs? The dispenser was empty Tuesday night."),
 (47, "Dev Patel", "Yes, I'll have the dispenser checked every shift and stocked. Thanks for flagging it. OK, have a safe shift."),
]
with open(os.path.join(OUT, "Second Shift Safety Huddle.txt"), "w", encoding="utf-8") as f:
    f.write("Second Shift Safety Huddle\nNovember 20, 2026\n\n")
    for t, name, text in huddle:
        f.write(f"[{hms_ms(t)[:8]}] {name}: {text}\n")

# ---------------------------------------------------------------- 6. project daily standup (.docx)
atlas = [
 (3,   "Chris Romero", "Morning, everyone. It's Atlas Line 3 Retrofit, day 12. Let's keep it tight. Same order as usual. Nadia, you're up."),
 (11,  "Nadia Kowalski", "Yesterday I finished the electrical drawings for the new conveyor controls and sent them to the panel shop. Today I'm on the safety PLC logic for the light curtains. No blockers, but I need the final guarding layout from Jorge to finish the zone mapping."),
 (36,  "Jorge Medina", "That's me. Yesterday the guard fence posts went in on the infeed side. Today we finish the outfeed side and hang the doors. You'll have the final layout by end of day, Nadia."),
 (52,  "Nadia Kowalski", "Perfect, thanks."),
 (55,  "Chris Romero", "Any blockers, Jorge?"),
 (58,  "Jorge Medina", "One. The interlock switches for the doors haven't shipped yet. The supplier says Thursday, which puts us right at the edge for Friday's dry run."),
 (72,  "Chris Romero", "OK. I'll call the supplier after this and see if we can get them expedited or split-shipped. Wei?"),
 (79,  "Wei Zhang", "Yesterday I updated the standard work for the operators to match the new station layout and walked it with second shift. Today I'm doing the same with first shift and starting the training sign-off sheet. No blockers."),
 (98,  "Chris Romero", "Great. Ashley?"),
 (101, "Ashley Brennan", "Yesterday I ran capability on the new torque tool. Cpk came in at 1.6, so we're good. Today I'm writing up the first-piece inspection checklist for Friday. One risk: we only have one calibrated torque gauge, so if it goes out for calibration we're stuck."),
 (124, "Chris Romero", "Good callout. Let's see if we can borrow a second gauge from Line 1 for the week. Can you check with their quality tech?"),
 (132, "Ashley Brennan", "Yes, I'll ask today."),
 (136, "Chris Romero", "Summary for the board: Friday dry run is still on, at risk on the interlock switches. My actions: I chase the switch supplier. Jorge gets Nadia the guarding layout by end of day. Ashley asks Line 1 about a backup torque gauge. Wei finishes first-shift training. Thanks, everybody. Let's have a safe day."),
]
teams_docx(os.path.join(OUT, "Atlas Line 3 Retrofit Daily Standup-en-US.docx"), "Atlas Line 3 Retrofit Daily Standup",
           "December 2, 2026, 7:30AM", atlas)

# ---------------------------------------------------------------- 5. NOT a transcript (should fail)
with open(os.path.join(OUT, "Supplier Call Notes.txt"), "w", encoding="utf-8") as f:
    f.write("Supplier call - notes\n\n"
            "- Steel price increase expected in Q1, roughly 4%\n"
            "- Ask about consignment stock for 11-gauge sheet\n"
            "- Follow up with quote by next week\n")

print("done")
