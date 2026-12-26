"""Phase 110 · Order maturity of the backlog."""

from .reports import empty

TITLE = "Order maturity of the backlog"
GOAL = "Break down open cards for missing description, checklist and unfinished predecessors."


def evaluate(d):
    done={x["id"] for x in d.tasks if x["state"]=="done"}
    result=[]
    for x in d.tasks:
        if x["id"] in done or x["archived"]:
            continue
        missing=[k for k in ("description","checklist") if not x[k]]
        deps=sorted(set(x["dependsOn"])-done)
        result.append(dict(task=x["id"],missing=missing,waiting=deps,ready=not (missing or deps)))
    return result


def example(t):
    """Ready and multi-blocked card."""
    x=dict(id=1,state="todo",archived=False,checklist=[{}],description="ok",dependsOn=[])
    d=empty(tasks=[x,dict(x,id=2,description="",dependsOn=[1])])
    t.assertEqual([x["ready"] for x in evaluate(d)],[True,False])
