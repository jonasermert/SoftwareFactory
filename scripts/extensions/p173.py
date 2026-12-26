"""Phase 173 · Recognize double-lettered sections."""
from collections import Counter
from .reports import empty

TITLE = "Recognize double-lettered sections"
GOAL = "Detecting Collisions from Family, Weight and Style."


def evaluate(d):
    counts=Counter((g["family"],x.get("weight",400),x.get("style","normal")) for g in d.spec.get("flutter",{}).get("fonts",[]) for x in g["fonts"])
    return [dict(family=k[0],weight=k[1],style=k[2],entries=n) for k,n in counts.items() if n>1]


def example(t):
    """Implicit weight 400 and explicit standard section."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.spec["flutter"]["fonts"]=[dict(family="A",fonts=[{},dict(weight=400),dict(style="italic")])]
    t.assertEqual(evaluate(d)[0]["entries"],2)
