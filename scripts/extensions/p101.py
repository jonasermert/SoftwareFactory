"""Phase 101 · Tasks without acceptance criteria."""

from .reports import empty

TITLE = "Tasks without acceptance criteria"
GOAL = "List open cards without a checklist by priority."


def evaluate(d):
    rank={"critical":0,"high":1,"normal":2,"low":3}
    return [dict(task=x["id"],priority=x["priority"]) for x in sorted(d.tasks,key=lambda r:(rank[r["priority"]],r["id"]))
            if x["state"]!="done" and not x["archived"] and not x["checklist"]]


def example(t):
    """Hide a card with a checkpoint."""
    x=dict(id=5,state="todo",archived=False,priority="high",checklist=[])
    d=empty(tasks=[x,dict(x,id=6,checklist=[{}])])
    t.assertEqual(evaluate(d),[dict(task=5,priority="high")])
