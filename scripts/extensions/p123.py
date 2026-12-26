"""Phase 123 · Contradictions between CI attempts."""
from collections import defaultdict
from .reports import empty

TITLE = "Contradictions between CI attempts"
GOAL = "Recognize different results over trials per workflow run and job."


def evaluate(d):
    groups=defaultdict(list)
    for r in d.ci:
        for j in r["jobs"]:
            groups[(r["commit"],r["id"],j["job"])].append((r["attempt"],j["state"]))
    return [dict(commit=k[0],run=k[1],job=k[2],attempts=sorted(v)) for k,v in groups.items() if len(set(s for n,s in v))>1]


def example(t):
    """Exclude objection in the case of identical job on different commits."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[r(1,"passed"),dict(r(2,"step-failed"),commit="b")])
    t.assertEqual(evaluate(d),[])
    d.ci.append(r(3,"step-failed"))
    t.assertEqual(len(evaluate(d)),1)
