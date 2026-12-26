"""Phase 113 · UTC-day flow rate."""
from collections import Counter
from datetime import datetime, timezone
from .reports import empty

TITLE = "UTC-day flow rate"
GOAL = "Count completed runs by end date and result."


def evaluate(d):
    counts=Counter((datetime.fromtimestamp(r["ended"],timezone.utc).date().isoformat(),r["state"]) for r in d.runs if "ended" in r)
    return [dict(day=k[0],state=k[1],count=v) for k,v in sorted(counts.items())]


def example(t):
    """Midnight Change and Missing End."""
    d=empty(runs=[dict(ended=x,state="passed") for x in (86399,86400)]+[{}])
    t.assertEqual(len(evaluate(d)),2)
