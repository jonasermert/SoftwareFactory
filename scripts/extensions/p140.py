"""Phase 140 · Recurrent PR findings."""
from collections import defaultdict
from .reports import empty

TITLE = "Recurrent PR findings"
GOAL = "Bring together findings identifiers from at least two different PR heads."


def evaluate(d):
    groups=defaultdict(set)
    for p in d.prs:
        for finding in p["head"]["findings"] or []:
            groups[finding].add(p["head"]["commit"])
    return [dict(finding=k,commits=sorted(v)) for k,v in groups.items() if len(v)>1]


def example(t):
    """Double measurement of the same head."""
    x=dict(head=dict(commit="a",findings=["f"]))
    d=empty(prs=[x,x])
    t.assertEqual(evaluate(d),[])
    d.prs.append(dict(head=dict(commit="b",findings=["f"])))
    t.assertEqual(evaluate(d)[0]["commits"],["a","b"])
