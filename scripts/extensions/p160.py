"""Phase 160 · Cost forecast for full queue."""

from .reports import empty

TITLE = "Cost forecast for full queue"
GOAL = "Setting up not yet reserved local git steps against available time."


def evaluate(d):
    booked={x["run"] for x in d.usage}
    jobs=[j for j in d.runs if j["state"] in ("waiting","blocked") and j["id"] not in booked]
    if not jobs:
        return []
    seconds=sum(5*len(j["checks"]) for j in jobs)
    limit=d.limits.get("EUR")
    available=limit["seconds"]-sum(x["seconds"] for x in d.usage if x["currency"]=="EUR") if limit else None
    return [dict(waiting=len(jobs),required=seconds,available=available,overrun=max(0,seconds-available) if limit else None)]


def example(t):
    """Already reserved order does not double count."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(runs=[dict(j,state="waiting"),dict(j,id="y",state="waiting")],usage=[dict(x,reserved=True)],limits=dict(EUR=dict(seconds=10)))
    t.assertEqual(evaluate(d)[0]["overrun"],3)
