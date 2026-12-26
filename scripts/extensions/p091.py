"""Phase 91 · Set availability targets and error budgets for factory services."""
from datetime import datetime,timezone,timedelta
from .common import require,choice,report,card,json_field

TITLE = "Availability targets"


def evaluate(days,history,target,minimum,maintenance):
    require(type(target) in (float,int) and 0<target<=100 and type(minimum) is int and minimum>=1)
    records=[]
    for day in days:
        if day in maintenance:
            continue
        good,total=history.get(day,[0,0])
        require(0<=good<=total<=1440)
        records.append(dict(day=day,success=good,failed=total-good,unknown=1440-total))
    count=sum(v["success"]+v["failed"] for v in records)
    failures=sum(v["failed"] for v in records)
    return dict(observed=count,failed=failures,unknown=sum(v["unknown"] for v in records),
                availability=round(100*(count-failures)/count,4) if count>=minimum else None,
                remaining=round(count*(100-target)/100-failures,3) if count>=minimum else None,trend=records)


def affected(status,service,runs,stamp):
    intervals=[(r["start"],r.get("end") or stamp) for r in status["incidents"] if r["component"]==service]
    return sorted({j["id"] for j in runs if j.get("started") and
                   any(j["started"]<end and (j.get("ended") or stamp)>start for start,end in intervals)})


def windows(status, service, days, maintenance):
    intervals=[]
    for day in days:
        if day in maintenance:
            continue
        start=int(datetime.fromisoformat(day).replace(tzinfo=timezone.utc).timestamp())
        end=start+86400
        for row in status["incidents"]:
            if row["component"]!=service:
                continue
            left=max(row["start"],start)
            right=min(row.get("end") or end,end)
            if left<right:
                intervals.append(dict(component=service,start=left,end=right))
    return dict(incidents=intervals)


def panel(c):
    if not c.admin:
        yield card("Service objectives · Administrator required")
        return
    status=c.store.service_status.read()
    services=sorted(status["components"])
    if c.op=="set":
        key=c.fields["Service"]
        policy=json_field(c)
        require(key in services and 1<=policy["days"]<=89 and isinstance(policy["maintenance"],list))
        require(type(policy["days"]) is int and type(policy["minimum"]) is int and
                all(datetime.strptime(day,"%Y-%m-%d").date().isoformat()==day for day in policy["maintenance"]))
        evaluate([],{},policy["target"],policy["minimum"],[])
        c.save("slo",key,policy)
    yield card("UTC days completed","Leave out maintenance days. Missing Minutes Count Separately.",
        actions=[choice("Setting the goal","set",Service=services,**{"Enter JSON":'{"days":7,"target":99.5,"minimum":100,"maintenance":[]}'})])
    today=datetime.now(timezone.utc).date()
    for service in services:
        policy=c.get("slo",service)
        if not policy:
            continue
        dates=[(today-timedelta(days=i)).isoformat() for i in range(policy["days"],0,-1)]
        value=evaluate(dates,status["history"].get(service,{}),policy["target"],policy["minimum"],policy["maintenance"])
        stamp=datetime.now(timezone.utc).timestamp()
        events=windows(status,service,dates,policy["maintenance"])
        ids=affected(events,service,c.all("run"),stamp)
        value["overlappingRuns"]=ids
        current=status["components"][service]
        yield report(service,dict(policy=policy,result=value),
             "Current · "+("unknown" if current is None else "Available" if current else "Failure to meet"),
             "Time overlap · "+(", ".join(ids) or "None"),
             "Missing target" if value["remaining"] is not None and value["remaining"]<0 else
             "Too few measurements" if value["remaining"] is None else "In budget",
             f"Measured {value['observed']} · Failure to meet the requirements {value['failed']} · Missing {value['unknown']}",
             f"Availability {value['availability']} % · Budgetary balance {value['remaining']} Measurements",
             "Calculation · Sample × (1 − Target share - error",*[str(r) for r in value["trend"]])


def example(t):
    incident={"incidents":[dict(component="api",start=100,end=200)]}
    t.assertEqual(affected(incident,"api",[dict(id="a",started=50,ended=101),dict(id="b",started=200)],300),["a"])
    x=evaluate(["2026-01-01","2026-01-02","2026-01-03"],{"2026-01-01":[99,100]},99,10,["2026-01-02"])
    t.assertEqual(x["remaining"],0)
    t.assertEqual(x["unknown"],2780)
    t.assertIsNone(evaluate(["day"],{},99,10,[])["availability"])
