"""Phase 111 · Waiting time before start."""
from statistics import median
from math import ceil
from .reports import empty

TITLE = "Waiting time before start"
GOAL = "median and 95. Calculate percentile of waiting time for started runs."


def evaluate(d):
    x=sorted(r["started"]-r["created"] for r in d.runs if "started" in r and r["started"]>=r["created"])
    return [dict(count=len(x),median=median(x),p95=x[ceil(.95*len(x))-1])] if x else []


def example(t):
    """Exclude a never started order."""
    d=empty(runs=[dict(started=2,created=0),dict(started=4,created=0),dict(created=0)])
    t.assertEqual(evaluate(d),[dict(count=2,median=3,p95=4)])
