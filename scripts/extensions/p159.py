"""Phase 159 · Expenditure per carton."""
from collections import Counter
from collections import defaultdict
from .reports import empty

TITLE = "Expenditure per carton"
GOAL = "Bundle costs and open reservations per card, version and currency."


def evaluate(d):
    jobs={j["id"]:j for j in d.runs}
    totals=defaultdict(Counter)
    for x in d.usage:
        j=jobs.get(x["run"])
        if j:
            group=totals[j["task"],j["version"],x["currency"]]
            group["reserved" if x["reserved"] else "billed"]+=x["cents"] or 0
            group["unknown"]+=int(x["cents"] is None)
    return [dict(task=k,version=v,currency=code,**total) for (k,v,code),total in totals.items()]


def example(t):
    """Describe parallel versions separately."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(runs=[j,dict(j,id="two",version=2)],usage=[x,dict(x,run="two",reserved=True,cents=3)])
    t.assertEqual(len(evaluate(d)),2)
    t.assertEqual(evaluate(d)[1]["reserved"],3)
