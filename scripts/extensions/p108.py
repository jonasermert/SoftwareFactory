"""Phase 108 · Tasks covered multiple times."""
from collections import defaultdict
from .reports import empty

TITLE = "Tasks covered multiple times"
GOAL = "Grouping the same titles after normalization of capitalization and empty space."


def evaluate(d):
    groups=defaultdict(list)
    for x in d.tasks:
        if not x["archived"]:
            groups[" ".join(x["title"].casefold().split())].append(x["id"])
    return [dict(cards=ids) for ids in groups.values() if len(ids)>1]


def example(t):
    """omit archived duplicates."""
    d=empty(tasks=[dict(title=s,id=i,archived=i==2) for i,s in enumerate(["ABC x","abc    X","abc x"])])
    t.assertEqual(evaluate(d),[dict(cards=[0,1])])
