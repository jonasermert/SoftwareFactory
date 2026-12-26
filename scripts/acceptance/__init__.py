"""Issue-specific evidence, isolated from the release decision."""
from functools import partial
from importlib import import_module
from importlib.util import find_spec

from scripts.extensions.common import card, checkout, choice, digest, now, report, require

PACKS = {
    "hosts": "Operation and equipment 44–100",
    "references": "Reference projects 501–540",
    "projects": "Acquisition and generator 541–570",
    "development": "Development 571–600",
    "architecture": "Architecture 601–700",
    "quality": "Quality 701–800",
    "delivery": "Supply chain 801–900",
    "operations": "Operations 901–1000",
}


def sections():
    pages = {}
    seen = set()
    for key, title in PACKS.items():
        name = f"{__name__}.{key}"
        if not find_spec(name):
            continue
        module = import_module(name)
        cases = {str(item["phase"]): item for item in module.CASES}
        if len(cases) != len(module.CASES) or seen.intersection(cases):
            raise ValueError("Phase duplicate")
        seen.update(cases)
        pages["proof_" + key] = ("Acceptance · " + title, partial(panel, key=key, cases=cases))
    return pages


def field(c, name, limit):
    value = c.fields[name].strip()
    require(0 < len(value) <= limit and value.isprintable())
    return value


def panel(c, key, cases):
    _, head = checkout(c)
    actor = c.user["name"]
    kind = "proof_" + key
    if c.op:
        c.access()
        require(c.op in ("record", "verify", "reject") and c.ref in cases)
        require(head and head == c.fields["commit"], "Working copy modified.")
        case = cases[c.ref]
        history = c.get(kind, c.ref, [])
        require(c.fields["version"] == digest([case, history]), "Changes in status.")
        if c.op == "record":
            observations = [field(c, f"Check {i+1}", 300) for i in range(len(case["checks"]))]
            history.insert(0, dict(phase=case["phase"], issue=case["issue"], commit=head,
                                   contract=digest(case), author=actor, time=now(),
                                   environment=field(c, "Environment", 120),
                                   reference=field(c, "Evidence", 200), observations=observations))
        else:
            require(history and history[0]["commit"] == head and history[0]["contract"] == digest(case))
            row = history[0]
            require("review" not in row and row["author"].casefold() != actor.casefold())
            row["review"] = dict(actor=actor, time=now(), accepted=c.op == "verify",
                                 note=field(c, "Reason", 300))
        c.save(kind, c.ref, history[:5])
    records = {str(h[0]["phase"]): h for h in c.all(kind) if h}
    statuses = {}
    for ref, case in cases.items():
        row = records.get(ref, [{}])[0]
        if not row:
            status = "open"
        elif not head or row["commit"] != head or row["contract"] != digest(case):
            status = "Re-test"
        elif "review" not in row:
            status = "Review pending"
        else:
            status = "confirmed" if row["review"]["accepted"] else "Changes requested"
        statuses[ref] = status
    yield report("Bench test", dict(project=c.key, commit=head, status=statuses, release=None),
                 f"{list(statuses.values()).count('confirmed')} of {len(cases)} confirmed",
                 "Enter only cleaned observations. All project members can read it.",
                 head or "First Link a Working Copy.")
    for ref, case in cases.items():
        history = records.get(ref, [])
        actions = []
        if head and c.operator:
            fixed = dict(commit=head, version=digest([case, history]))
            if statuses[ref] == "Review pending":
                if history[0]["author"].casefold() != actor.casefold():
                    for label, op in (("Confirm", "verify"), ("Return", "reject")):
                        actions.append(choice(label, op, ref, fixed, Reason=""))
            else:
                fields = {f"Check {i+1}": "" for i in range(len(case["checks"]))}
                actions.append(choice("Submit observations", "record", ref, fixed,
                                      Environment="", Evidence="", **fields))
        lines = [f"{i+1}. {s}" for i, s in enumerate(case["checks"])]
        if history:
            row = history[0]
            lines.extend([row["author"], row["environment"], row["reference"], *row["observations"]])
            if "review" in row:
                lines.append(row["review"]["note"])
        yield report(f"{ref} · {case['title']} · {statuses[ref]}", dict(case=case, history=history),
                     *lines, actions=actions)
