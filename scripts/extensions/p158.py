"""Phase 158 · Time budget scope."""
from statistics import median
from .reports import empty

TITLE = "Time budget scope"
GOAL = "Estimate the number of other similar runs from the median measured runtimes."


def evaluate(d):
    out=[]
    for code,l in d.limits.items():
        rows=[r for r in d.usage if r["currency"]==code]
        samples=[r["seconds"] for r in rows if not r["reserved"] and r["seconds"]>0]
        typical=median(samples) if samples else None
        left=max(0,l["seconds"]-sum(r["seconds"] for r in rows))
        out.append(dict(currency=code,n=len(samples),median=typical,runs=int(left//typical) if typical else None))
    return out


def example(t):
    """Missing sample and zero time."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(limits=dict(EUR=dict(seconds=32)),usage=[dict(x,seconds=0)])
    t.assertIsNone(evaluate(d)[0]["runs"])
    d.usage.append(x)
    t.assertEqual(evaluate(d)[0]["runs"],3)
