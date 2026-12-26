"""Phase 161 · Test machine with last feedback."""

from .reports import empty

TITLE = "Test machine with last feedback"
GOAL = "Show age and current status of active computers with unknown messages."


def evaluate(d):
    return sorted([dict(node=n["id"],age=d.now-n["seen"] if n["seen"] else None,
                        status="unknown" if not n["seen"] else "fresh" if 0<=d.now-n["seen"]<300 else "stale")
                   for n in d.nodes if n["state"]=="active"],key=lambda r:r["age"] if r["age"] is not None else -1,reverse=True)


def example(t):
    """Response at the expiry limit."""
    n=dict(id="a",name="A",os="Linux",arch="arm64",state="active",seen=100,verified=True,slots=2,free=2,actions=["tree"],sdks={"git":"2.45"})
    d=empty(now=120,nodes=[n],pairs={"a":"connected"})
    d.now=400
    t.assertEqual(evaluate(d)[0]["status"],"stale")
