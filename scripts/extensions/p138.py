"""Phase 138 · Test spread per project."""
from collections import Counter
from collections import defaultdict
from .reports import empty

TITLE = "Test spread per project"
GOAL = "Determine the number of comparable unstable groups per platform and SDK."


def evaluate(d):
    groups=defaultdict(list)
    for row in d.tests:
        if row["result"] in ("passed","failed"):
            groups[(row["test"],row["commit"],row["platform"],row["sdk"])].append(row)
    counts=Counter(k[2:] for k,v in groups.items() if len({x["result"] for x in v})==2)
    return [dict(platform=k[0],sdk=k[1],unstable=n) for k,n in counts.most_common()]


def example(t):
    """A constant and a changing series."""
    x=dict(test="ui",sdk="3",platform="linux",commit="sha",run="one",result="failed")
    d=empty(tests=[x,dict(x,test="api"),dict(x,run="two",result="passed")])
    t.assertEqual(evaluate(d)[0]["unstable"],1)
