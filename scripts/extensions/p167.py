"""Phase 167 · Due reservations."""

from .reports import empty

TITLE = "Due reservations"
GOAL = "Show time to expiration with separate states before and after start."


def evaluate(d):
    return sorted([dict(run=j["id"],node=j["node"],seconds=j["until"]-d.now,
                        started="started" in j,state=j["state"]) for j in d.runs
                   if j.get("node") and j["state"] in ("leased","remote","interrupted")],key=lambda x:x["seconds"])


def example(t):
    """Expired started reservation."""
    x=dict(id="x",node="a",state="remote",until=300)
    d=empty(now=310,runs=[dict(x,started=100)])
    t.assertEqual(evaluate(d)[0]["seconds"],-10)
    t.assertTrue(evaluate(d)[0]["started"])
