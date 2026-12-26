"""Phase 122 · Limiting First Faulty Job."""

from .reports import empty

TITLE = "Limiting First Faulty Job"
GOAL = "Per attempt call all jobs with actually failed step and run identifier."


def evaluate(d):
    return [dict(run=r["id"],attempt=r["attempt"],job=j["job"],first=j.get("first"),cause=j.get("message"))
            for r in d.ci for j in r["jobs"] if j["state"]=="step-failed"]


def example(t):
    """Mistakes without step separately."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[r(1,"before-steps"),r(2,"step-failed")])
    t.assertEqual([x["attempt"] for x in evaluate(d)],[2])
