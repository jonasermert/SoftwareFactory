"""Phase 115 · Repetition rate per order."""
from collections import Counter
from collections import defaultdict
from .reports import empty

TITLE = "Repetition rate per order"
GOAL = "First runs and subsequent orders by card version."


def evaluate(d):
    counts=defaultdict(Counter)
    for j in d.runs:
        counts[j["task"],j["version"]]["retry" if j.get("parent") else "initial"]+=1
    return [dict(task=k,version=v,initial=x["initial"],retry=x["retry"],percent=round(100*x["retry"]/sum(x.values()),2))
            for (k,v),x in counts.items()]


def example(t):
    """Separate two versions of the same card."""
    d=empty(runs=[dict(task=1,version=v,parent=p) for v,p in [(1,""),(1,"a"),(2,"")]])
    t.assertEqual([v["percent"] for v in evaluate(d)],[50,0])
