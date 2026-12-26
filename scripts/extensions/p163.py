"""Phase 163 · Individual failure points in the computer pool."""
from collections import defaultdict
from .reports import empty

TITLE = "Individual failure points in the computer pool"
GOAL = "Mark platforms with only one operational computer."


def usable(d,n):
    return n["state"]=="active" and n["verified"] and 0<=d.now-n["seen"]<300 and d.pairs.get(n["id"])=="connected"


def evaluate(d):
    pool=defaultdict(set)
    for n in d.nodes:
        if usable(d,n):
            pool[n["os"],n["arch"]].add(n["id"])
    return [dict(platform=k,only=next(iter(v))) for k,v in pool.items() if len(v)==1]


def example(t):
    """Two places of the same computer not double as redundancy."""
    n=dict(id="a",name="A",os="Linux",arch="arm64",state="active",seen=100,verified=True,slots=2,free=2,actions=["tree"],sdks={"git":"2.45"})
    d=empty(now=120,nodes=[n],pairs={"a":"connected"})
    d.nodes.append(n)
    t.assertEqual(len(evaluate(d)),1)
