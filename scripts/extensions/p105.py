"""Phase 105 · Overdue work by priority."""
from collections import defaultdict
from datetime import datetime, timezone
from .reports import empty

TITLE = "Overdue work by priority"
GOAL = "Group maturities relative to UTC day and show default in days."


def evaluate(d):
    from datetime import date
    groups=defaultdict(list)
    for x in d.tasks:
        if x["state"]!="done" and not x["archived"] and x["due"] and x["due"]<d.today:
            groups[x["priority"]].append(dict(task=x["id"],days=(date.fromisoformat(d.today)-date.fromisoformat(x["due"])).days))
    return [dict(priority=k,tasks=v) for k,v in sorted(groups.items())]


def example(t):
    """Card due today without delay."""
    x=dict(state="todo",archived=False,due="2026-03-01",priority="high",id=3)
    d=empty(tasks=[x,dict(x,due="2026-02-28")],today=x["due"])
    t.assertEqual(evaluate(d)[0]["tasks"],[dict(task=3,days=1)])
