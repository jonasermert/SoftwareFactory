"""Phase 165 · Non-executable test actions."""

from .reports import empty

TITLE = "Non-executable test actions"
GOAL = "Detect missing action combinations in the pool for waiting orders."


def usable(d,n):
    return n["state"]=="active" and n["verified"] and 0<=d.now-n["seen"]<300 and d.pairs.get(n["id"])=="connected"


def evaluate(d):
    out=[]
    for j in d.runs:
        if j["state"] in ("waiting","blocked") and not any(usable(d,n) and set(j["checks"])<=set(n["actions"])
              and all(n[k]==v for k,v in j.get("target",{}).items()) for n in d.nodes):
            out.append(dict(run=j["id"],required=j["checks"]))
    return out


def example(t):
    """Two computers can only use one substep each."""
    n=dict(id="a",name="A",os="Linux",arch="arm64",state="active",seen=100,verified=True,slots=2,free=2,actions=["tree"],sdks={"git":"2.45"})
    d=empty(now=120,nodes=[n],pairs={"a":"connected"})
    d.nodes.append(dict(n,id="b",actions=["commit"]))
    d.pairs["b"]="connected"
    d.runs=[dict(id="r",state="waiting",checks=["tree","commit"])]
    t.assertEqual(len(evaluate(d)),1)
