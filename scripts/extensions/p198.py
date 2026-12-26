"""Phase 198 · Reconciling transmission receipts."""
import re
from .reports import empty

TITLE = "Reconciling transmission receipts"
GOAL = "Compare completed computer runs with stored result receipt."


def evaluate(d):
    return [dict(run=j["id"],node=j["node"]) for j in d.runs if j.get("node") and
            j["state"] in ("passed","failed") and not re.fullmatch("[a-f0-9]{64}",d.receipts.get(j["id"]) or "")]


def example(t):
    """Missing or incorrectly formatted receipt."""
    j=dict(id="a",task=7,version=1,sha="old",head="abc",state="passed",checks=["tree"],results={},parent="")
    d=empty(runs=[dict(j,node="pi")],receipts={"a":"oops"})
    t.assertEqual(len(evaluate(d)),1)
    d.receipts["a"]="a"*64
    t.assertFalse(evaluate(d))
