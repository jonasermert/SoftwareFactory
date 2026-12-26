"""Phase 199 · Time sequence of test steps."""

from .reports import empty

TITLE = "Time sequence of test steps"
GOAL = "Detect missing or backward-running intervals within completed steps."


def evaluate(d):
    out=[]
    for j in d.runs:
        for step,record in j["results"].items():
            if record.get("start") is None or record.get("end") is None or record["end"]<record["start"]:
                out.append(dict(run=j["id"],step=step))
    return out


def example(t):
    """Identical timestamps and reversed boundaries."""
    j=dict(id="a",task=7,version=1,sha="old",head="abc",state="passed",checks=["tree"],results={},parent="")
    d=empty(runs=[dict(j,results={"tree":dict(start=1,end=1),"commit":dict(start=3,end=2)})])
    t.assertEqual(evaluate(d),[dict(run="a",step="commit")])
