"""Phase 139 · PR coverage under the base."""

from .reports import empty

TITLE = "PR coverage under the base"
GOAL = "Sort comparable PRs by loss in percentage points."


def evaluate(d):
    out=[]
    for pr in d.prs:
        a,b=pr["base"],pr["head"]
        if a["environment"]==b["environment"] and None not in (a["coverage"],b["coverage"]) and b["coverage"]<a["coverage"]:
            out.append(dict(pr=pr["number"],loss=round(a["coverage"]-b["coverage"],2)))
    return sorted(out,key=lambda r:-r["loss"])


def example(t):
    """Lack of basic coverage not counted as zero."""
    x=dict(environment="a",coverage=80)
    d=empty(prs=[dict(number=1,base=dict(x,coverage=None),head=x),dict(number=2,base=x,head=dict(x,coverage=75))])
    t.assertEqual(evaluate(d),[dict(pr=2,loss=5)])
