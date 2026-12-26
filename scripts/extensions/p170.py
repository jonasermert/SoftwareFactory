"""Phase 170 · Backlog of unclear results."""
from collections import defaultdict
from .reports import empty

TITLE = "Backlog of unclear results"
GOAL = "Group interrupted runs according to the available result, standstill and unexplained condition."


def evaluate(d):
    groups=defaultdict(list)
    for j in d.runs:
        if j["state"]=="interrupted":
            status="Result" if "report" in j.get("late",{}) else "Standstill" if "stop" in j.get("late",{}) else "Unclear"
            groups[status].append(j["id"])
    return [dict(proof=k,runs=sorted(v),count=len(v)) for k,v in groups.items()]


def example(t):
    """Delayed result and lack of proof."""
    x=dict(id="x",node="a",state="remote",until=300)
    d=empty(runs=[dict(x,state="interrupted"),dict(x,id="y",state="interrupted",late={"report":{}})])
    t.assertEqual({i["proof"] for i in evaluate(d)},{"Unclear","Result"})
