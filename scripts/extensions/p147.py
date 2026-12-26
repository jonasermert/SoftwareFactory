"""Phase 147 · Obsolete orders."""

from .reports import empty

TITLE = "Obsolete orders"
GOAL = "Reconcile saved card revision with the current board level."


def evaluate(d):
    latest={x["taskId"]:x for x in d.orders}
    rev={t["id"]:t["revision"] for t in d.tasks}
    return [dict(task=k,exported=v["taskRevision"],current=rev.get(k)) for k,v in latest.items() if v["taskRevision"]!=rev.get(k)]


def example(t):
    """Unchanged revision alongside obsolete."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(orders=[x,dict(x,taskId=2)],tasks=[dict(id=1,revision=2),dict(id=2,revision=3)])
    t.assertEqual(evaluate(d),[dict(task=2,exported=2,current=3)])
