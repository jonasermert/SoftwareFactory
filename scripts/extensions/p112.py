"""Phase 112 · Long-distance tyres."""

from .reports import empty

TITLE = "Long-distance tyres"
GOAL = "Group confirmed step lengths and reference the slowest run."


def evaluate(d):
    worst={}
    for r in d.runs:
        for k,v in r["results"].items():
            if v.get("end") is None or v["end"]<v["start"]:
                continue
            elapsed=v["end"]-v["start"]
            if k not in worst or elapsed>worst[k]["seconds"]:
                worst[k]=dict(step=k,run=r["id"],seconds=elapsed)
    return list(worst.values())


def example(t):
    """Measure parallel overlapping steps separately."""
    d=empty(runs=[dict(id="r",results={"a":dict(start=1,end=4),"b":dict(start=1,end=3)})])
    t.assertEqual([x["seconds"] for x in evaluate(d)],[3,2])
