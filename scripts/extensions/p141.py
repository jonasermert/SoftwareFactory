"""Phase 141 · Open specification decisions."""

from .reports import empty

TITLE = "Open specification decisions"
GOAL = "Per current order form showing the missing first decision."


def evaluate(d):
    latest={x["taskId"]:x for x in d.orders}
    seen={v["sha"] for v in d.votes if v["stage"]=="spec"}
    return [dict(task=k,version=v["version"]) for k,v in latest.items() if v["sha256"] not in seen]


def example(t):
    """Release of an earlier version."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(orders=[x],votes=[dict(v,sha="old")])
    t.assertEqual(evaluate(d),[dict(task=1,version=2)])
