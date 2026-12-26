"""Phase 129 · CI-proof to local runs."""

from .reports import empty

TITLE = "CI-proof to local runs"
GOAL = "Finding locally passed commits without a suitable successful CI attempt."


def evaluate(d):
    covered={r["commit"] for r in d.ci if r["jobs"] and not r.get("partial") and all(j["state"]=="passed" for j in r["jobs"])}
    return [dict(local=r["id"],commit=r["head"]) for r in d.runs if not r.get("node") and r["state"]=="passed" and r["head"] not in covered]


def example(t):
    """Success on another commit."""
    j=lambda state:dict(job="browser (firefox)",state=state)
    r=lambda n,state:dict(id=1,workflow="Web acceptance",attempt=n,commit="a",jobs=[j(state)])
    d=empty(ci=[r(1,"passed")],runs=[dict(state="passed",id="local",head="b")])
    t.assertEqual(len(evaluate(d)),1)
