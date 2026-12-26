"""Phase 119 · Reconstructing Parallelism."""
from collections import Counter
from .reports import empty

TITLE = "Reconstructing Parallelism"
GOAL = "Determine maximum overlap of completed running intervals."


def evaluate(d):
    changes=Counter()
    for r in d.runs:
        if "started" in r and r.get("ended",0)>r["started"]:
            changes[r["started"]]+=1
            changes[r["ended"]]-=1
    peak=current=0
    first=None
    for at in sorted(changes):
        current+=changes[at]
        if current>peak:
            peak,first=current,at
    return [dict(maximum=peak,first=first)] if changes else []


def example(t):
    """Direct change without overlap."""
    d=empty(runs=[dict(started=1,ended=2),dict(started=2,ended=3)])
    t.assertEqual(evaluate(d)[0]["maximum"],1)
