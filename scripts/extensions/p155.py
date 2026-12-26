"""Phase 155 · Time spent on repetitions."""
from collections import Counter
from .reports import empty

TITLE = "Time spent on repetitions"
GOAL = "Compare measured seconds for initial runs and repetitions per project."


def evaluate(d):
    jobs={j["id"]:j for j in d.runs}
    times=Counter()
    for x in d.usage:
        if x["run"] in jobs and not x["reserved"]:
            times["retry" if jobs[x["run"]].get("parent") else "initial"]+=x["seconds"]
    return [dict(initial=times["initial"],retry=times["retry"])] if times else []


def example(t):
    """Include second repetition."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(runs=[j,dict(j,id="b",parent="j"),dict(j,id="c",parent="b")],usage=[x,dict(x,run="b"),dict(x,run="c")])
    t.assertEqual(evaluate(d),[dict(initial=8,retry=16)])
