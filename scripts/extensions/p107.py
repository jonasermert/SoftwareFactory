"""Phase 107 · Make sprint residues visible."""
from collections import Counter
from .reports import empty

TITLE = "Make sprint residues visible"
GOAL = "Count open cards per milestone and unallocated remaining work."


def evaluate(d):
    counts=Counter(x["milestone"] for x in d.tasks if x["state"]!="done" and not x["archived"])
    return [dict(sprint=k or "Backlog",remaining=n) for k,n in counts.most_common()]


def example(t):
    """A sprint with a finished and open card."""
    x=dict(milestone=1,state="todo",archived=False)
    d=empty(tasks=[x,dict(x,state="done"),dict(x,milestone=None)])
    t.assertEqual(evaluate(d),[dict(sprint=1,remaining=1),dict(sprint="Backlog",remaining=1)])
