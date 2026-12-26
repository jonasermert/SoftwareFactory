"""Phase 126 · Matching container architectures."""
from collections import defaultdict
from .reports import empty

TITLE = "Matching container architectures"
GOAL = "Compare AMD64 and ARM64 per commit with the last observed experiment."


def evaluate(d):
    required=["container (amd64)","container (arm64)"]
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
    """AMD64 success in the absence of ARM64."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[dict(r(1,"passed"),jobs=[dict(j("passed"),job="container (amd64)")])])
    t.assertEqual(evaluate(d)[0]["open"],["container (arm64)"])
