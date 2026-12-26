"""Phase 192 · Examining orphaned decisions."""

from .reports import empty

TITLE = "Examining orphaned decisions"
GOAL = "Finding decisions with missing version or different checksum."


def evaluate(d):
    orders={(x["taskId"],x["version"]):x for x in d.orders}
    out=[]
    for vote in d.votes:
        ref=orders.get((vote["task"],vote["version"]))
        if not ref or vote["sha"]!=ref["sha256"] or vote["head"]!=ref["commit"]:
            out.append(dict(task=vote["task"],version=vote["version"],stage=vote["stage"]))
    return out


def example(t):
    """Same version number for wrong SHA."""
    d=empty(orders=[dict(taskId=1,version=1,sha256="new",commit="a")],votes=[dict(task=1,version=1,sha="old",stage="spec")])
    t.assertEqual(len(evaluate(d)),1)
