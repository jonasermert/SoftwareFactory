"""Authenticated review of an externally verified rehearsal bundle."""
import re
from scripts.acceptance import field
from .common import checkout, choice, digest, now, report, require, version


def panel(c):
    _, head = checkout(c)
    actor = c.user["name"]
    row = c.get("rehearsal","latest",{})
    if c.op:
        c.access()
        require(head and c.ref==digest([head,row]),"Changes in status.")
        sha = field(c,"SHA256",64)
        require(re.fullmatch("[a-f0-9]{64}",sha))
        note = field(c,"Finding",400)
        if c.op=="submit":
            row = dict(commit=head,sha256=sha,author=actor,time=now(),note=note,
                       reference=field(c,"Evidence",200))
        else:
            require(c.op in ("accept","reject") and row.get("commit")==head and
                    sha==row["sha256"] and not row.get("review") and
                    actor.casefold()!=row["author"].casefold())
            row["review"] = dict(actor=actor,time=now(),accepted=c.op=="accept",note=note)
        version(c,"rehearsal_history",row)
        c.save("rehearsal","latest",row)
    actions = []
    current = bool(head and row.get("commit")==head)
    ref = digest([head,row])
    if head and c.operator:
        actions.append(choice("Submitting package","submit",ref,SHA256="",Evidence="",Finding=""))
        if current and not row.get("review") and actor.casefold()!=row["author"].casefold():
            for op,title in (("accept","Confirming test"),("reject","Request for reworking")):
                actions.append(choice(title,op,ref,SHA256="",Finding=""))
    status = "No current package"
    if current:
        status = "Cross-check open" if not row.get("review") else (
            "Confirmed" if row["review"]["accepted"] else "Changes requested")
    yield report("General sample · "+status, row if c.operator else dict(current=current),
                 head, "Check the package locally with verify. Remaining deficiencies in the findings.",
                 row.get("reference") if c.operator else None,
                 row.get("sha256") if c.operator else None,
                 row.get("note") if c.operator else None,
                 row.get("review",{}).get("note") if c.operator else None,actions=actions)
