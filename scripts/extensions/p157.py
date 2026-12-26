"""Phase 157 · Budget up to the warning threshold."""
from math import ceil
from .reports import empty

TITLE = "Budget up to the warning threshold"
GOAL = "Determine remaining time and cents until the first warning point."


def evaluate(d):
    out=[]
    for code,l in d.limits.items():
        rows=[v for v in d.usage if v["currency"]==code]
        left={k:ceil(l[k]*l["warning"]/100)-sum(x[k] for x in rows) if all(x[k] is not None for x in rows) else None
              for k in ("seconds","cents")}
        out.append(dict(currency=code,remaining=left))
    return out


def example(t):
    """threshold already exceeded."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(limits=dict(EUR=dict(seconds=10,cents=20,warning=70)),usage=[x])
    t.assertEqual(evaluate(d)[0]["remaining"]["seconds"],-1)
