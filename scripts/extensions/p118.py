"""Phase 118 · Processing time without queue."""
from collections import defaultdict
from statistics import median
from .reports import empty

TITLE = "Processing time without queue"
GOAL = "Compare duration between start and end by result."


def evaluate(d):
    groups=defaultdict(list)
    invalid=[]
    for job in d.runs:
        if "started" in job and "ended" in job:
            elapsed=job["ended"]-job["started"]
            if elapsed<0:
                invalid.append(dict(invalid=job["id"]))
            else:
                groups[job["state"]].append(elapsed)
    return [dict(state=k,median=median(v),count=len(v)) for k,v in groups.items()]+invalid


def example(t):
    """Treat negative time period as invalid."""
    d=empty(runs=[dict(id="x",started=5,ended=2)])
    t.assertEqual(evaluate(d),[dict(invalid="x")])
