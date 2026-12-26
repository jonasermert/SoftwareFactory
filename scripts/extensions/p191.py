"""Phase 191 · Contracts without a valid commitment."""

from .reports import empty

TITLE = "Contracts without a valid commitment"
GOAL = "Check job SHA and stored content digest against the scheme."


def evaluate(d):
    from scripts.work_orders import verify
    out=[]
    for x in d.orders:
        try:
            verify(x)
        except (ValueError,TypeError,KeyError):
            out.append(dict(task=x.get("taskId"),version=x.get("version"),invalid=True))
    return out


def example(t):
    """Manipulated field of application."""
    d=empty(orders=[dict(taskId=1,version=1,commit="not-a-sha")])
    t.assertTrue(evaluate(d)[0]["invalid"])
