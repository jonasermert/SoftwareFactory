"""Phase 106 · Workload per worker."""
from collections import Counter
from .reports import empty

TITLE = "Workload per worker"
GOAL = "Counting cards by worker and showing unassigned work separately."


def evaluate(d):
    workers=Counter(x["agent"] or "Not allocated" for x in d.tasks if x["state"]=="doing" and not x["archived"])
    return [dict(worker=k,count=n) for k,n in workers.most_common()]


def example(t):
    """Two active cards and one completed."""
    x=dict(agent="qa",state="doing",archived=False)
    d=empty(tasks=[x,x,dict(x,state="done")])
    t.assertEqual(evaluate(d),[dict(worker="qa",count=2)])
