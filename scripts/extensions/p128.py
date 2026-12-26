"""Phase 128 · Recognizing Incomplete Job Lists."""

from .reports import empty

TITLE = "Recognizing Incomplete Job Lists"
GOAL = "Report empty or cut-off calls with run and attempt."


def evaluate(d):
    return [dict(run=r["id"],attempt=r["attempt"],jobs=len(r["jobs"]),partial=bool(r.get("partial")))
            for r in d.ci if not r["jobs"] or r.get("partial")]


def example(t):
    """Incomplete List of Successful Single Jobs."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[dict(r(1,"passed"),partial=True),r(2,"passed")])
    t.assertEqual(len(evaluate(d)),1)
