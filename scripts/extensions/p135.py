"""Phase 135 · Test Coverage Between Commits."""
from collections import defaultdict
from .reports import empty

TITLE = "Test Coverage Between Commits"
GOAL = "Show test identifiers per platform and SDK only on one of the two selected commits."


def evaluate(d):
    tests=defaultdict(set)
    for x in d.tests:
        if x["result"] in ("passed","failed"):
            tests[(x["commit"],x["platform"],x["sdk"])].add(x["test"])
    result=[]
    for pr in d.prs:
        a,b=pr["base"]["commit"],pr["head"]["commit"]
        for platform,sdk in sorted({k[1:] for k in tests if k[0] in (a,b)}):
            old,new=tests.get((a,platform,sdk)),tests.get((b,platform,sdk))
            result.append(dict(pr=pr["number"],platform=platform,sdk=sdk,added=sorted(new-old) if old and new else None,
                               removed=sorted(old-new) if old and new else None))
    return result


def example(t):
    """New and omitted test."""
    x=dict(test="ui",sdk="3",platform="linux",commit="sha",run="one",result="failed")
    d=empty(tests=[x,dict(x,test="other",commit="b")],prs=[dict(number=1,base=dict(commit="sha"),head=dict(commit="b"))])
    t.assertEqual(evaluate(d)[0]["removed"],["ui"])
    t.assertEqual(evaluate(d)[0]["added"],["other"])
