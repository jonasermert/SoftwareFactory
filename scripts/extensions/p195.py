"""Phase 195 · Recognising invalid subsequent contracts."""

from .reports import empty

TITLE = "Recognising invalid subsequent contracts"
GOAL = "Detecting missing parent runs, self-referencing and deviating card bindings."


def evaluate(d):
    by_id={j["id"]:j for j in d.runs}
    out=[]
    for j in d.runs:
        if not j.get("parent"):
            continue
        p=by_id.get(j["parent"])
        if not p or j==p or any(j[k]!=p[k] for k in ("task","version","sha","head")):
            out.append(dict(run=j["id"],parent=j["parent"]))
    return out


def example(t):
    """Successor with a wrong card."""
    j=dict(id="a",task=7,version=1,sha="old",head="abc",state="passed",checks=["tree"],results={},parent="")
    d=empty(runs=[j,dict(j,id="b",parent="a",task=8)])
    t.assertEqual(evaluate(d),[dict(run="b",parent="a")])
