"""Phase 166 · Occupation against reservations."""
from collections import Counter
from .reports import empty

TITLE = "Occupation against reservations"
GOAL = "Check registered free places and active reservations per computer."


def evaluate(d):
    from scripts.ops_core import ACTIVE
    used=Counter(r.get("node") for r in d.runs if r["state"] in ACTIVE)
    return [dict(node=n["id"],declared=n["free"],expected=n["slots"]-used[n["id"]]) for n in d.nodes
            if n["free"]+used[n["id"]]!=n["slots"]]


def example(t):
    """Interrupted order holds the place."""
    n=dict(id="a",name="A",os="Linux",arch="arm64",state="active",seen=100,verified=True,slots=2,free=2,actions=["tree"],sdks={"git":"2.45"})
    d=empty(now=120,nodes=[n],pairs={"a":"connected"})
    d.runs=[dict(node="a",state="interrupted")]
    t.assertEqual(evaluate(d)[0]["expected"],1)
