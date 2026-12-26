"""Phase 125 · Coverage of the browser matrix."""
from collections import defaultdict
from .reports import empty

TITLE = "Coverage of the browser matrix"
GOAL = "Name Missing or Failed Mandatory Browsers Per Commit."


def evaluate(d):
    required=["browser (chromium)","browser (firefox)","browser (webkit)"]
    groups=defaultdict(dict)
    for r in d.ci:
        if r["workflow"]!="Web acceptance":
            continue
        statuses=groups[r["commit"]]
        for j in r["jobs"]:
            k=j["job"]
            order=(r["id"],r["attempt"])
            if k not in statuses or statuses[k][0]<order:
                statuses[k]=(order,j["state"])
    return [dict(commit=key,open=[k for k in required if v.get(k,(0,None))[1]!="passed"]) for key,v in groups.items()]


def example(t):
    """Fehlendes WebKit neben zwei Erfolgen."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[dict(r(1,"passed"),jobs=[j("passed"),dict(j("passed"),job="browser (chromium)")])])
    t.assertEqual(evaluate(d)[0]["open"],["browser (webkit)"])
