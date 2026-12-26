"""Phase 130 · Cross-platform CI view."""
from collections import defaultdict
from .reports import empty

TITLE = "Cross-platform CI view"
GOAL = "Bring together web and Windows workflows with open or conflicting results."


def evaluate(d):
    groups=defaultdict(lambda:defaultdict(set))
    for r in d.ci:
        if r["workflow"] in ("Windows Desktop","Web acceptance"):
            states=groups[r["commit"]][r["workflow"]]
            states.update(j["state"] for j in r["jobs"] if j["job"]!="publish")
            if r.get("partial"):
                states.add("partial")
    return [dict(commit=k,web=sorted(v["Web acceptance"]),windows=sorted(v["Windows Desktop"]),
                 open=any(v[name]!={"passed"} for name in ("Web acceptance","Windows Desktop"))) for k,v in groups.items()]


def example(t):
    """A green and a fancy workflow."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[r(1,"passed"),dict(r(1,"before-steps"),workflow="Windows Desktop")])
    t.assertTrue(evaluate(d)[0]["open"])
