"""Phase 153 · Reservations without active running."""

from .reports import empty

TITLE = "Reservations without active running"
GOAL = "Identify orphaned budget reservations including run ID."


def evaluate(d):
    from scripts.ops_core import ACTIVE
    active={j["id"] for j in d.runs if j["state"] in ACTIVE}
    return [dict(run=x["run"],seconds=x["seconds"]) for x in d.usage if x["reserved"] and x["run"] not in active]


def example(t):
    """Continue to protect interrupted run."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(runs=[dict(j,state="interrupted")],usage=[dict(x,reserved=True),dict(x,run="old",reserved=True)])
    t.assertEqual(evaluate(d),[dict(run="old",seconds=8)])
