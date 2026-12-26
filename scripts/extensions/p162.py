"""Phase 162 · Capacity usable by architecture."""
from collections import Counter
from .reports import empty

TITLE = "Capacity usable by architecture"
GOAL = "Free confirmed places of fresh connected computers count by system and architecture."


def usable(d,n):
    return n["state"]=="active" and n["verified"] and 0<=d.now-n["seen"]<300 and d.pairs.get(n["id"])=="connected"


def evaluate(d):
    pool=Counter()
    for n in d.nodes:
        if usable(d,n):
            pool[n["os"],n["arch"]]+=n["free"]
    return [dict(os=k[0],arch=k[1],free=v) for k,v in pool.items()]


def example(t):
    """Exclude paused target."""
    n=dict(id="a",name="A",os="Linux",arch="arm64",state="active",seen=100,verified=True,slots=2,free=2,actions=["tree"],sdks={"git":"2.45"})
    d=empty(now=120,nodes=[n],pairs={"a":"connected"})
    d.nodes.append(dict(n,state="paused"))
    t.assertEqual(evaluate(d)[0]["free"],2)
