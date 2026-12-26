"""Phase 114 · Queue age."""

from .reports import empty

TITLE = "Queue age"
GOAL = "Sort waiting and blocked runs by age and distinguish cause."


def evaluate(d):
    return [dict(run=j["id"],seconds=max(0,d.now-j["created"]),state=j["state"],reason=j.get("reason",""))
            for j in sorted(d.runs,key=lambda j:j["created"]) if j["state"] in ("waiting","blocked")]


def example(t):
    """Remove newly started run from the list."""
    d=empty(now=20,runs=[dict(id="a",created=1,state="running"),dict(id="b",created=2,state="blocked")])
    t.assertEqual(evaluate(d)[0]["seconds"],18)
