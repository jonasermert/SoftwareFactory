"""Phase 121 · CI failures by workflow."""

from .reports import empty

TITLE = "CI failures by workflow"
GOAL = "Counting errors before the first step after workflow and attempt."


def evaluate(d):
    return [dict(workflow=r["workflow"],run=r["id"],attempt=r["attempt"],before=sum(j["state"]=="before-steps" for j in r["jobs"])) for r in d.ci]


def example(t):
    """Ignoring skipped jobs."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[r(1,"skipped"),r(2,"before-steps")])
    t.assertEqual([x["before"] for x in evaluate(d)],[0,1])
