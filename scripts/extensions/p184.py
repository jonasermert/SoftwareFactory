"""Phase 184 · Localize deep directory structures."""

from .reports import empty

TITLE = "Localize deep directory structures"
GOAL = "Longest relative paths and risk points over 200 Show signs."


def evaluate(d):
    items=sorted(d.files,key=lambda p:(-len(p),p))
    return [dict(path=p,length=len(p),risk=len(p)>200) for i,p in enumerate(items) if i<10 or len(p)>200]


def example(t):
    """Threshold and subfolders."""
    d=empty(files={"x"*200:{},"a/"+"y"*199:{}})
    t.assertEqual([x["risk"] for x in evaluate(d)],[True,False])
