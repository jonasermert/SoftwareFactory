"""Phase 132 · Small sample tests."""
from collections import defaultdict
from .reports import empty

TITLE = "Small sample tests"
GOAL = "Identify groups with less than three completed trials."


def evaluate(d):
    groups=defaultdict(list)
    for row in d.tests:
        if row["result"] in ("passed","failed"):
            groups[(row["test"],row["commit"],row["platform"],row["sdk"])].append(row)
    return [dict(group=k,count=len(v)) for k,v in groups.items() if len(v)<3]


def example(t):
    """The limit of two to three runs."""
    x=dict(test="ui",sdk="3",platform="linux",commit="sha",run="one",result="failed")
    d=empty(tests=[x,dict(x,run="two")])
    t.assertEqual(evaluate(d)[0]["count"],2)
    d.tests.append(dict(x,run="three"))
    t.assertFalse(evaluate(d))
