"""Phase 144 · Duration between release stages."""
from collections import defaultdict
from datetime import datetime, timezone
from .reports import empty

TITLE = "Duration between release stages"
GOAL = "Measure time between specification and review per version."


def evaluate(d):
    events=defaultdict(dict)
    for v in d.votes:
        events[(v["task"],v["version"])][v["stage"]]=datetime.fromisoformat(v["created"])
    return [dict(task=k,version=n,seconds=(v["review"]-v["spec"]).total_seconds())
            for (k,n),v in events.items() if "review" in v and "spec" in v]


def example(t):
    """No time to change version."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(votes=[dict(v,created="2026-01-01 10:00:00"),dict(v,version=3,stage="review",created="2026-01-01 10:10:00")])
    t.assertEqual(evaluate(d),[])
    d.votes[1]["version"]=2
    t.assertEqual(evaluate(d)[0]["seconds"],600)
