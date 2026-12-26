"""Phase 150 · Multiple linked source issues."""
from collections import defaultdict
from .reports import empty

TITLE = "Multiple linked source issues"
GOAL = "Compile current orders of different cards for the same issue."


def evaluate(d):
    latest={x["taskId"]:x for x in d.orders}
    groups=defaultdict(list)
    for key,x in latest.items():
        groups[x["issue"]].append(key)
    return [dict(issue=i,tasks=sorted(v)) for i,v in groups.items() if len(v)>1]


def example(t):
    """Count multiple versions of a card only once."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(orders=[x,x,dict(x,taskId=2)])
    t.assertEqual(evaluate(d),[dict(issue="123",tasks=[1,2])])
