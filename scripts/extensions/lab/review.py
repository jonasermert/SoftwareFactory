"""Commit-bound human review. Lab samples cannot create review decisions."""
from ..common import card, choice, checkout, digest, now, report, require
from .b491 import THEMES

GROUPS = [(208,211,"Project terminal"),(211,221,"Project templates")] + [
    (221+10*i,231+10*i,name) for i,name in enumerate(THEMES)]
MAX_AGE = 30*86400


def state(row, head, clock):
    if not row:
        return "open"
    if not head or row["commit"] != head:
        return "different commit"
    if not 0 <= clock-row["submitted"] <= MAX_AGE:
        return "expired"
    if "review" not in row:
        return "Review pending"
    return "verified" if row["review"]["accepted"] else "Changes requested"


# A review aid only. No risk category overrides a missing acceptance.
HIGH_IMPACT = {
    208: "Orders and Confidential Expenditure",
    271: "Data Losses in Migration",
    281: "Data loss in reconciliation",
    391: "Supply chain integrity",
    411: "Execution by Worker",
    421: "Isolation of the checkout",
    441: "Distribution of artefacts",
    481: "Recoverability",
    491: "Total acceptance",
}
STATUS_ORDER = ("Changes requested", "different commit", "expired", "open", "Review pending")


def priorities(statuses):
    """Rank the latest evidence without reading project data a second time."""
    gaps = []
    for start, stop, title in GROUPS:
        for phase in range(start, stop):
            status = statuses[phase]
            if status == "verified":
                continue
            if status == "Changes requested":
                level, reason = 1, "Test returned"
            elif start in HIGH_IMPACT:
                level, reason = 1, HIGH_IMPACT[start]
            elif status in ("different commit", "expired"):
                level, reason = 2, "Renewing proof"
            else:
                level, reason = 3, "Confirmation missing"
            gaps.append(dict(phase=phase, topic=title, status=status,
                             priority=level, reason=reason))
    return sorted(gaps, key=lambda gap: (
        gap["priority"], STATUS_ORDER.index(gap["status"]), gap["phase"]))


def clean(c, key, limit):
    value = c.fields[key].strip()
    require(0 < len(value) <= limit and all(ch.isprintable() or ch in "\n\r" for ch in value))
    return value


def panel(c):
    _, head = checkout(c)
    clock = now()
    actor = c.user["name"]
    if c.op:
        c.access()
        require(head and c.op in ("submit","accept","reject"))
        require(c.fields["commit"] == head, "Commit modified. Reload.")
        phase = clean(c,"Phase",3)
        require(phase.isascii() and phase.isdecimal() and 208 <= int(phase) <= 500)
        history = c.get("phase_review",phase,[])
        current = history[0] if history else None
        if c.op == "submit":
            require(state(current,head,clock) not in ("Review pending","verified"),
                    "Already submitted or examined.")
            entry = dict(phase=int(phase),project=c.key,commit=head,author=actor,
                         submitted=clock,reference=clean(c,"Evidence",300),
                         result=clean(c,"Observation",600),scope=clean(c,"Environment",120))
            history.insert(0,entry)
        else:
            require(state(current,head,clock) == "Review pending" and c.ref == digest(current),
                    "Submission modified.")
            require(actor.casefold()!=current["author"].casefold(),"Second account required.")
            current["review"] = dict(reviewer=actor,at=clock,accepted=c.op=="accept",
                                     reason=clean(c,"Reason",400))
        c.save("phase_review",phase,history[:10])
    records = {row[0]["phase"]:row[0] for row in c.all("phase_review") if row}
    statuses = {n:state(records.get(n),head,clock) for n in range(208,501)}
    gaps = priorities(statuses)
    count = len(statuses) - len(gaps)
    actions = []
    if c.operator and head:
        actions.append(choice("Submit for check","submit",fixed={"commit":head},
                              Phase="221",Environment="Web, Chromium",Evidence="Report identifier or checksum",
                              Observation="Tested procedure and result"))
    yield report(f"Evidence · {count} of 293 verified",
                 dict(project=c.key,commit=head,asOf=clock,status=statuses,latest=records,
                      priorities=gaps,release=None),
                 head or "Linking Project to Submit Evidence.",
                 "Two accounts · 30 Days valid · No automatic release",
                 "Enter only cleaned data. All project members can read the information.",
                 actions=actions)
    if gaps:
        yield card("501 · Risk-weighted exposure amount",
                   "P1 first · The complete list is in the export of proof.",
                   *(f"P{g['priority']} · {g['phase']} · {g['topic']} · {g['status']} · {g['reason']}"
                     for g in gaps[:5]))
    for start,stop,title in GROUPS:
        remaining = [str(n) for n in range(start,stop) if statuses[n]!="verified"]
        yield card(f"{start}–{stop-1} · {title}", "Open · "+", ".join(remaining) if remaining else "Verified")
    for n,row in sorted(records.items()):
        actions = []
        if c.operator and statuses[n]=="Review pending" and actor.casefold()!=row["author"].casefold():
            for label,op in [("Confirming proof","accept"),("Request for reworking","reject")]:
                actions.append(choice(label,op,digest(row),fixed={"Phase":str(n),"commit":head},
                                      Reason="Record test result"))
        yield report(f"{n} · {statuses[n]}",c.get("phase_review",str(n)),
                     row["author"]+" · "+row["scope"],row["reference"],row["result"],
                     row.get("review",{}).get("reason"), actions=actions)
