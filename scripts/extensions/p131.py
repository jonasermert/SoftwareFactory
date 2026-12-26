"""Phase 131 · Percentage of error per test."""
from collections import Counter
from collections import defaultdict
from .reports import empty

TITLE = "Percentage of error per test"
GOAL = "Calculate errors, complete trials and percentage per test identifier."


def evaluate(d):
    counts=defaultdict(Counter)
    for x in d.tests:
        if x["result"] in ("passed","failed"):
            counts[x["test"]][x["result"]]+=1
    return [dict(test=k,failures=v["failed"],total=sum(v.values()),percent=round(100*v["failed"]/sum(v.values()),2)) for k,v in counts.items()]


def example(t):
    """Remove aborted attempts from the denominator."""
    x=dict(test="ui",sdk="3",platform="linux",commit="sha",run="one",result="failed")
    d=empty(tests=[x,dict(x,result="cancelled"),dict(x,result="passed")])
    t.assertEqual(evaluate(d)[0]["percent"],50)
