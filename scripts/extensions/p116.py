"""Phase 116 · Success after repetition."""

from .reports import empty

TITLE = "Success after repetition"
GOAL = "Linking errors to the result of their direct successor."


def evaluate(d):
    children={r["parent"]:r for r in d.runs if r.get("parent")}
    return [dict(failure=r["id"],retry=children[r["id"]]["id"],state=children[r["id"]]["state"])
            for r in d.runs if r["state"]=="failed" and r["id"] in children]


def example(t):
    """Leave open the ongoing repetition."""
    d=empty(runs=[dict(id="one",state="failed"),dict(id="two",parent="one",state="running")])
    t.assertEqual(evaluate(d)[0]["state"],"running")
