"""Consolidate installed phase evidence without inferring completion from issue state."""
from collections import Counter
from importlib import import_module

from scripts.acceptance import PACKS, sections
from scripts.extensions.common import card, checkout, digest, now, report, require
from scripts.extensions.lab import blocks
from scripts.extensions.lab.review import state


def status(row, case, head, clock):
    if not row:
        return "open"
    if not head or row.get("commit") != head:
        return "different commit"
    if row.get("contract") != digest(case) or row.get("issue") != case["issue"]:
        return "Criteria modified"
    submitted = row.get("time")
    if type(submitted) is not int or not 0 <= submitted <= clock:
        return "Check time"
    review = row.get("review")
    if not review:
        return "Review pending"
    if (not row.get("author") or not review.get("actor") or
            row["author"].strip().casefold() == review["actor"].strip().casefold() or
            type(review.get("time")) is not int or not submitted <= review["time"] <= clock):
        return "Review review"
    return "verified" if review.get("accepted") is True else "Changes requested"


def collect(c, head, clock):
    rows = []
    for page in sections():
        key = page.removeprefix("proof_")
        module = import_module("scripts.acceptance." + key)
        records = {h[0]["phase"]:h[0] for h in c.all(page) if h}
        for case in module.CASES:
            n = case["phase"]
            row = records.get(n)
            rows.append(dict(phase=n, issue=case["issue"], section=PACKS[key],
                             status=status(row, case, head, clock)))
    records = {h[0]["phase"]:h[0] for h in c.all("phase_review") if h}
    for start, module in blocks().items():
        for n, tool in module.TOOLS.items():
            row = records.get(n)
            result = state(row, head, clock)
            if result == "verified":
                reviewer = row["review"].get("reviewer", "").strip().casefold()
                if not reviewer or reviewer == row["author"].strip().casefold():
                    result = "Review review"
            rows.append(dict(phase=n, issue=tool[0], section=f"{start}–{start+9} · {module.TITLE}",
                             status=result))
    rows.sort(key=lambda row:row["phase"])
    require(len({r["phase"] for r in rows}) == len({r["issue"] for r in rows}) == len(rows))
    return dict(schema="factory.phase-evidence.v1", project=c.key, commit=head, asOf=clock,
                counts=dict(Counter(r["status"] for r in rows)), entries=rows, release=None)


def panel(c):
    require(not c.op)
    _, head = checkout(c)
    data = collect(c, head, now())
    entries = data["entries"]
    confirmed = data["counts"].get("verified", 0)
    yield report(f"Overview of evidence · {confirmed} of {len(entries)} verified", data,
                 head or "Linking Project to Match the Commit.",
                 "Only installed test areas. GitHub status and release remain separate.",
                 "The export contains statuses and issue numbers without account names or free texts.")
    grouped = {}
    for entry in entries:
        grouped.setdefault(entry["section"], []).append(entry)
    for section, group in grouped.items():
        counts = Counter(r["status"] for r in group)
        next_row = next((r for r in group if r["status"]!="verified"), None)
        yield card(section, " · ".join(f"{n} {s}" for s,n in sorted(counts.items())),
                   f"Next checkpoint · Phase {next_row['phase']}" if next_row else "All entries checked")
