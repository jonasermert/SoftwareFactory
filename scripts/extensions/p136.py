"""Phase 136 · Reproducible test errors."""
from collections import defaultdict
from .reports import empty

TITLE = "Reproducible test errors"
GOAL = "Report at least three failures without success under the same conditions with references."


def evaluate(d):
    groups=defaultdict(list)
    for row in d.tests:
        if row["result"] in ("passed","failed"):
            groups[(row["test"],row["commit"],row["platform"],row["sdk"])].append(row)
    return [dict(group=k,runs=sorted(x["run"] for x in v)) for k,v in groups.items()
            if len(v)>=3 and all(x["result"]=="failed" for x in v)]


def example(t):
    """Success prevents classification."""
    x=dict(test="ui",sdk="3",platform="linux",commit="sha",run="one",result="failed")
    d=empty(tests=[dict(x,run=str(i)) for i in range(3)])
    t.assertEqual(len(evaluate(d)),1)
    d.tests.append(dict(x,result="passed",run="4"))
    t.assertFalse(evaluate(d))
