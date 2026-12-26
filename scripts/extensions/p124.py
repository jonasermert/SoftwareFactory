"""Phase 124 · Evaluating CI restart."""
from collections import defaultdict
from .reports import empty

TITLE = "Evaluating CI restart"
GOAL = "Compare the first and last attempt per job to a recovery."


def evaluate(d):
    groups=defaultdict(list)
    for r in d.ci:
        for j in r["jobs"]:
            groups[(r["commit"],r["id"],j["job"])].append((r["attempt"],j["state"]))
    return [dict(run=k[1],job=k[2],first=min(v)[1],last=max(v)[1],recovered=max(v)[1]=="passed")
            for k,v in groups.items() if len(v)>1 and min(v)[1] in ("step-failed","before-steps","interrupted")]


def example(t):
    """Mistakes with later success."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[r(2,"passed"),r(1,"before-steps")])
    t.assertTrue(evaluate(d)[0]["recovered"])
