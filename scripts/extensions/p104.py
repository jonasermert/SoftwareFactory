"""Phase 104 · Shortages due to common predecessors."""
from collections import Counter
from .reports import empty

TITLE = "Shortages due to common predecessors"
GOAL = "Sort open predecessors by number of directly waiting tasks."


def evaluate(d):
    active={x["id"]:x for x in d.tasks if x["state"]!="done" and not x["archived"]}
    counts=Counter(k for x in active.values() for k in set(x["dependsOn"]) if k in active)
    return [dict(task=k,waiting=n) for k,n in counts.most_common() if n>1]


def example(t):
    """omitting the successor."""
    x=dict(id=1,state="todo",archived=False,dependsOn=[])
    d=empty(tasks=[x,dict(x,id=2,dependsOn=[1]),dict(x,id=3,dependsOn=[1]),dict(x,id=4,state="done",dependsOn=[1])])
    t.assertEqual(evaluate(d),[dict(task=1,waiting=2)])
