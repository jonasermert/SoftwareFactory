"""Phase 133 · Platform-specific test errors."""
from collections import defaultdict
from .reports import empty

TITLE = "Platform-specific test errors"
GOAL = "Finding platforms with opposite stable results on the same commit and SDK."


def evaluate(d):
    groups=defaultdict(lambda:defaultdict(set))
    for x in d.tests:
        if x["result"] in ("passed","failed"):
            groups[(x["test"],x["commit"],x["sdk"])][x["platform"]].add(x["result"])
    result=[]
    for key,variants in groups.items():
        passed=[k for k,v in variants.items() if v=={"passed"}]
        failed=[k for k,v in variants.items() if v=={"failed"}]
        if passed and failed:
            result.append(dict(group=key,passed=sorted(passed),failed=sorted(failed)))
    return result


def example(t):
    """Leaving out a mixed result as unclear."""
    x=dict(test="ui",sdk="3",platform="linux",commit="sha",run="one",result="failed")
    d=empty(tests=[x,dict(x,platform="mac",result="passed")])
    t.assertEqual(evaluate(d)[0]["failed"],["linux"])
    d.tests.append(dict(x,result="passed"))
    t.assertEqual(evaluate(d),[])
