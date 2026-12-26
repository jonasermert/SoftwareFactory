"""Phase 117 · Determine the break point."""
from collections import Counter
from .reports import empty

TITLE = "Determine the break point"
GOAL = "Group aborted runs after the last confirmed test step."


def evaluate(d):
    counts=Counter()
    for job in d.runs:
        if job["state"]=="cancelled":
            ended={k:v["end"] for k,v in job["results"].items() if v.get("end") is not None}
            counts[max(ended,key=ended.get) if ended else "Without confirmation"]+=1
    return [dict(last=k,count=n) for k,n in counts.most_common()]


def example(t):
    """Cancellation before the first step."""
    d=empty(runs=[dict(state="cancelled",results={})])
    t.assertEqual(evaluate(d)[0]["last"],"Without confirmation")
