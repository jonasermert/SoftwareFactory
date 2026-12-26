"""Phase 193 · Reconciliation of run and order."""

from .reports import empty

TITLE = "Reconciliation of run and order"
GOAL = "Compare the order digest and commit of each run with the corresponding version."


def evaluate(d):
    refs={(o["taskId"],o["version"],o["commit"],o["sha256"]) for o in d.orders}
    return [dict(run=j["id"],task=j["task"],version=j["version"]) for j in d.runs
            if (j["task"],j["version"],j["head"],j["sha"]) not in refs]


def example(t):
    """Old run with valid historical version."""
    j=dict(id="a",task=7,version=1,sha="old",head="abc",state="passed",checks=["tree"],results={},parent="")
    d=empty(runs=[j],orders=[dict(taskId=7,version=v,commit="abc",sha256=s) for v,s in [(1,"old"),(2,"new")]])
    t.assertFalse(evaluate(d))
    d.runs[0]["head"]="another"
    t.assertEqual(len(evaluate(d)),1)
