"""Phase 143 · Revisions per card."""
from collections import Counter
from .reports import empty

TITLE = "Revisions per card"
GOAL = "Revise decisions by level and map version."


def evaluate(d):
    counts=Counter((v["task"],v["version"],v["stage"]) for v in d.votes if v["verdict"]=="revise")
    return [dict(task=k[0],version=k[1],stage=k[2],count=n) for k,n in counts.items()]


def example(t):
    """Revision with two stages."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(votes=[v,dict(v,stage="review",verdict="revise")])
    t.assertEqual(evaluate(d)[0]["stage"],"review")
