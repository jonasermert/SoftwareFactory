"""Phase 134 · SDK-dependent regressions."""
from collections import defaultdict
from .reports import empty

TITLE = "SDK-dependent regressions"
GOAL = "Mark Contradictory Results per SDK with unchanged platform and SHA."


def evaluate(d):
    groups=defaultdict(lambda:defaultdict(set))
    for x in d.tests:
        if x["result"] in ("passed","failed"):
            groups[(x["test"],x["commit"],x["platform"])][x["sdk"]].add(x["result"])
    result=[]
    for key,variants in groups.items():
        passed=[k for k,v in variants.items() if v=={"passed"}]
        failed=[k for k,v in variants.items() if v=={"failed"}]
        if passed and failed:
            result.append(dict(group=key,passed=sorted(passed),failed=sorted(failed)))
    return result


def example(t):
    """Do not mix different commits."""
    x=dict(test="ui",sdk="3",platform="linux",commit="sha",run="one",result="failed")
    d=empty(tests=[x,dict(x,sdk="4",commit="b",result="passed")])
    t.assertEqual(evaluate(d),[])
    d.tests.append(dict(x,sdk="4",result="passed"))
    t.assertEqual(evaluate(d)[0]["passed"],["4"])
