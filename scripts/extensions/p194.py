"""Phase 194 · Missing steps in successful runs."""

from .reports import empty

TITLE = "Missing steps in successful runs"
GOAL = "Check the success status against all required step results."


def evaluate(d):
    out=[]
    for j in d.runs:
        if j["state"]!="passed":
            continue
        missing=[k for k in j["checks"] if j["results"].get(k,{}).get("ok") is not True]
        if missing or not j["checks"]:
            out.append(dict(run=j["id"],missing=missing or ["Test plan missing"]))
    return out


def example(t):
    """One omitted test step."""
    j=dict(id="a",task=7,version=1,sha="old",head="abc",state="passed",checks=["tree"],results={},parent="")
    d=empty(runs=[j])
    t.assertEqual(evaluate(d)[0]["missing"],["tree"])
