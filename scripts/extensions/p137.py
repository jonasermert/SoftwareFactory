"""Phase 137 · Incomplete test runs."""
from collections import defaultdict
from .reports import empty

TITLE = "Incomplete test runs"
GOAL = "List abort and incomplete measurement by running characteristic."


def evaluate(d):
    groups=defaultdict(list)
    for x in d.tests:
        if x["result"] in ("cancelled","incomplete"):
            groups[x["run"]].append([x["test"],x["result"]])
    return [dict(run=k,missing=v) for k,v in groups.items()]


def example(t):
    """Cancellation next to regular test error."""
    x=dict(test="ui",sdk="3",platform="linux",commit="sha",run="one",result="failed")
    d=empty(tests=[x,dict(x,result="incomplete")])
    t.assertEqual(evaluate(d)[0]["missing"],[["ui","incomplete"]])
