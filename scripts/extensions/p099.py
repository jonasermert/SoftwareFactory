"""Phase 99 · Test the operations manual and handover to a second operator."""
from .common import choice,card,report,version,now,members,require

TITLE = "Transfer of operations"
STEPS=["Initial installation","Permissions","Testing machines","Blocked order","Review","Disturbance","Restarting"]


def missing(rows,operator,trainer):
    return [s for s in STEPS if not any(r["operator"]==operator and r["trainer"]==trainer and
            operator!=trainer and r["step"]==s and r["result"]=="done" for r in rows)]


def guide(step):
    start=5+4*STEPS.index(step)
    return card("Manual · "+step,url=f"https://github.com/jonasermert/softwarefactory/blob/main/docs/handbook.md#L{start}-L{start+2}")


def panel(c):
    from .troubleshooting import help_cards
    yield from help_cards(c)
    for step in STEPS:
        yield guide(step)
    person=c.user["name"]
    others=sorted(set(members(c))-{person})
    if not others:
        yield card("Second project account missing","Open handover")
        return
    if c.op=="log":
        fields=c.fields
        require(fields["transfer by"] in others and fields["Step"] in STEPS and
                fields["Result"] in ("done","blocked") and fields["Responsible"] in others+[person])
        require(0<int(fields["Minutes"])<=1440 and fields["Observation"].strip() and fields["Subsequent step"].strip())
        version(c,"handover",dict(operator=person,trainer=fields["transfer by"],step=fields["Step"],
                result=fields["Result"],details=fields,time=now(),edition=1))
    rows=[r for r in c.all("handover") if r.get("edition")==1]
    yield card("Manual 1 · docs/handbook.md","Log in the fresh test profile yourself.",
        actions=[choice("Logging step","log",**{"transfer by":others,"Step":STEPS,"Result":["done","blocked"],
            "Minutes":"Time requirement","Observation":"Assistance and deviations","Responsible":others+[person],
            "Subsequent step":"Measure or not applicable"})] if c.operator else [])
    for trainer in others:
        subset=[r for r in rows if r["operator"]==person and r["trainer"]==trainer]
        latest={}
        for row in subset:
            if row["step"] not in latest or row["time"]>latest[row["step"]]["time"]:
                latest[row["step"]]=row
        todo=missing(latest.values(),person,trainer)
        yield report("transfer by "+trainer,subset,"Open · "+", ".join(todo) if todo else "Steps logged",
                     *[str(v["details"]) for v in latest.values()])


def example(t):
    rows=[dict(operator="a",trainer="b",step=s,result="done") for s in STEPS]
    t.assertEqual(missing(rows,"a","b"),[])
    t.assertTrue(guide("Review")["url"].endswith("#L21-L23"))
    t.assertEqual(missing(rows,"a","a"),STEPS)
