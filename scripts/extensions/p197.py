"""Phase 197 · Recalculate environmental checksums."""
from scripts.work_orders import digest
from .reports import empty

TITLE = "Recalculate environmental checksums"
GOAL = "Re-forming the checksum of stored tread profiles and identifying unknown profiles."


def evaluate(d):
    out=[]
    for j in d.runs:
        p=j.get("profile")
        if not p or p.get("sha256")!=digest({k:v for k,v in p.items() if k!="sha256"}):
            out.append(dict(run=j["id"],issue="Profile missing" if not p else "Digest different"))
    return out


def example(t):
    """Changed tool version."""
    j=dict(id="a",task=7,version=1,sha="old",head="abc",state="passed",checks=["tree"],results={},parent="")
    p=dict(git="1")
    p["sha256"]=digest(p)
    d=empty(runs=[dict(j,profile=p)])
    t.assertFalse(evaluate(d))
    p["git"]="2"
    t.assertEqual(len(evaluate(d)),1)
