"""Phase 164 · SDK distribution in the computer pool."""
from collections import Counter
from .reports import empty

TITLE = "SDK distribution in the computer pool"
GOAL = "Compare versions per SDK and system with the number of computers."


def evaluate(d):
    matrix=Counter()
    for n in d.nodes:
        if n["state"]!="removed":
            for sdk in ("git","python","dart","flutter"):
                matrix[n["os"],sdk,n["sdks"].get(sdk,"missing")]+=1
    return [dict(system=k,sdk=s,version=v,count=count) for (k,s,v),count in sorted(matrix.items())]


def example(t):
    """Two Git versions and missing SDK entry."""
    n=dict(id="a",name="A",os="Linux",arch="arm64",state="active",seen=100,verified=True,slots=2,free=2,actions=["tree"],sdks={"git":"2.45"})
    d=empty(now=120,nodes=[n],pairs={"a":"connected"})
    d.nodes.append(dict(n,sdks={"git":"2.46"}))
    t.assertEqual(len([v for v in evaluate(d) if v["sdk"]=="git"]),2)
    t.assertIn("missing",[v["version"] for v in evaluate(d)])
