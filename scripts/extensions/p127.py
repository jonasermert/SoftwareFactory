"""Phase 127 · Publications skipped."""

from .reports import empty

TITLE = "Publications skipped"
GOAL = "Separate skipped publish jobs from the actual build result."


def evaluate(d):
    return [dict(run=r["id"],attempt=r["attempt"],builds=[(x["job"],x["state"]) for x in r["jobs"] if x["job"]!="publish"])
            for r in d.ci if any(j["job"]=="publish" and j["state"]=="skipped" for j in r["jobs"])]


def example(t):
    """Successful build with skipped release."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[dict(r(1,"passed"),jobs=[j("passed"),dict(job="publish",state="skipped")])])
    t.assertEqual(evaluate(d)[0]["builds"][0][1],"passed")
