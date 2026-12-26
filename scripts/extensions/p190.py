"""Phase 190 · Shares of file types at the checkout."""
from collections import Counter
from pathlib import PurePosixPath
from .reports import empty

TITLE = "Shares of file types at the checkout"
GOAL = "After completion, calculate grouped file number and byte portions for port planning."


def evaluate(d):
    totals=Counter()
    counts=Counter()
    for path,item in d.files.items():
        ext=PurePosixPath(path).suffix.lower() or "Without ending"
        totals[ext]+=item["size"]
        counts[ext]+=1
    total=sum(totals.values())
    return [dict(extension=k,count=counts[k],bytes=n,percent=round(100*n/total,2) if total else None) for k,n in totals.most_common()]


def example(t):
    """File without ending and empty tree."""
    d=empty(files={"LICENSE":dict(size=25),"a.dart":dict(size=75)})
    t.assertEqual(evaluate(d)[1]["percent"],25)
    t.assertFalse(evaluate(empty()))
