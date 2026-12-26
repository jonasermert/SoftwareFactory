"""Phase 154 · Lack of settlement after closure."""

from .reports import empty

TITLE = "Lack of settlement after closure"
GOAL = "Check completed started runs without a completed booking."


def evaluate(d):
    billed={x["run"] for x in d.usage if not x["reserved"]}
    return [dict(run=j["id"],state=j["state"]) for j in d.runs if "started" in j and "ended" in j and j["id"] not in billed]


def example(t):
    """Cancellation before departure without reservation."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(runs=[dict(id="cancel",ended=3),dict(j,ended=8)])
    t.assertEqual(evaluate(d),[dict(run="j",state="passed")])
