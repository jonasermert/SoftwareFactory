"""Phase 169 · Unconfirmed adjustment."""

from .reports import empty

TITLE = "Unconfirmed adjustment"
GOAL = "Mark completed external checks without confirmed removal of temporary copy."


def evaluate(d):
    return [dict(run=j["id"],node=j["node"],state=j["state"]) for j in d.runs
            if j.get("node") and "ended" in j and j.get("clean") is not True]


def example(t):
    """Leave out locally executed order."""
    x=dict(id="x",node="a",state="remote",until=300)
    d=empty(runs=[dict(x,ended=2,state="failed"),dict(ended=2,state="passed")])
    t.assertEqual(len(evaluate(d)),1)
