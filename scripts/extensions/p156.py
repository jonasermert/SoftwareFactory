"""Phase 156 · Cost share of failed runs."""
from collections import Counter
from .reports import empty

TITLE = "Cost share of failed runs"
GOAL = "Evaluate written cents per currency and final state."


def evaluate(d):
    jobs={j["id"]:j for j in d.runs}
    amount=Counter()
    unknown=Counter()
    for x in d.usage:
        if not x["reserved"] and x["run"] in jobs:
            key=(x["currency"],jobs[x["run"]]["state"])
            amount[key]+=x["cents"] or 0
            unknown[key]+=int(x["cents"] is None)
    total=Counter()
    for (currency,state),n in amount.items():
        total[currency]+=n
    return [dict(currency=k,state=s,cents=n,unknown=unknown[k,s],share=n/total[k] if total[k] and not any(v for (code,_),v in unknown.items() if code==k) else None)
            for (k,s),n in amount.items()]


def example(t):
    """No addition of EUR and USD."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(runs=[dict(j,state="failed")],usage=[dict(x,cents=4),dict(x,currency="USD",cents=7)])
    t.assertEqual([i["cents"] for i in evaluate(d)],[4,7])
