"""Phase 142 · Open final reviews."""

from .reports import empty

TITLE = "Open final reviews"
GOAL = "List pending reviews with card identifier after released specification."


def evaluate(d):
    latest={x["taskId"]:x for x in d.orders}
    approved={v["sha"] for v in d.votes if v["stage"]=="spec" and v["verdict"]=="approve"}
    done={v["sha"] for v in d.votes if v["stage"]=="review"}
    return [dict(task=k,version=v["version"]) for k,v in latest.items() if v["sha256"] in approved-done]


def example(t):
    """Ignore the stopped specification."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(orders=[x],votes=[dict(v,verdict="stop")])
    t.assertEqual(evaluate(d),[])
    d.votes=[v]
    t.assertEqual(len(evaluate(d)),1)
