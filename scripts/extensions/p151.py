"""Phase 151 · Time prognosis against measurement."""

from .reports import empty

TITLE = "Time prognosis against measurement"
GOAL = "Compare estimates and seconds per completed run."


def evaluate(d):
    jobs={j["id"]:j for j in d.runs}
    out=[]
    for x in d.usage:
        job=jobs.get(x["run"])
        if job and not x["reserved"]:
            predicted=len(job["checks"])*5
            out.append(dict(run=x["run"],estimate=predicted,actual=x["seconds"],delta=x["seconds"]-predicted))
    return out


def example(t):
    """Exclude reservations without measurement."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(runs=[j],usage=[x,dict(x,reserved=True)])
    t.assertEqual([r["delta"] for r in evaluate(d)],[3])
