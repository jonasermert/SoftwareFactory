"""Phase 149 · Order changes by field."""
from collections import Counter
from .reports import empty

TITLE = "Order changes by field"
GOAL = "Changes in criteria, limits, scope and tests between successive versions shall include."


def evaluate(d):
    previous={}
    counts=Counter()
    for x in d.orders:
        old=previous.get(x["taskId"])
        if old:
            counts.update(k for k in ("criteria","limits","scope","tests") if old[k]!=x[k])
        previous[x["taskId"]]=x
    return [dict(field=k,changes=v) for k,v in counts.most_common()]


def example(t):
    """Several modified fields of the same version."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    x.update(criteria="a",limits="b",scope="c",tests="d")
    d=empty(orders=[x,dict(x,criteria="z",limits="y")])
    t.assertEqual(len(evaluate(d)),2)
