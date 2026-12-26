"""Phase 109 · Incomplete closeouts."""

from .reports import empty

TITLE = "Incomplete closeouts"
GOAL = "Identify completed cards with open checklist points."


def evaluate(d):
    out=[]
    for x in d.tasks:
        if x["state"]=="done":
            missing=[i for i,v in enumerate(x["checklist"],1) if not v["done"]]
            if missing:
                out.append(dict(task=x["id"],unchecked=missing))
    return out


def example(t):
    """Fully checked card."""
    x=dict(id=2,state="done",checklist=[dict(done=True)])
    d=empty(tasks=[x,dict(x,id=3,checklist=[dict(done=False)])])
    t.assertEqual(evaluate(d),[dict(task=3,unchecked=[1])])
