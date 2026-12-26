"""Phase 97 · Remove a full Flutter job on multiple target devices."""
from .common import card,choice,report,checkout,orders,digest,require,version,now
from .p079 import CASES
from .p073 import binding,gate
from .p074 import validate
from .p077 import match
from .p080 import METRICS
from scripts.approvals import author

TITLE = "Flutter-Pilot"


def coverage(devices):
    return {"Android detected":any(x["kind"]=="Android" for x in devices),
            "Multiple screen classes":len({x["screen"] for x in devices})>=2}


def complete(metrics):
    a,b=metrics["base"],metrics["current"]
    return a["profile"]==b["profile"] and a["warmup"]==b["warmup"] and all(
        a["metrics"][m] and b["metrics"][m] and b["metrics"][m]["p95"]<=metrics["limits"][m] for m in METRICS)


def panel(c):
    _,head=checkout(c)
    if not head:
        yield card("App commit missing")
        return
    if c.store.projects[c.key]["type"]!="flutter-app":
        yield card("Flutter app required")
        return
    docs=[d for d in orders(c) if d["commit"]==head]
    ids=[str(d["taskId"]) for d in docs]
    if not ids:
        yield card("Current app job missing",head)
        return
    plan=c.get("matrix",head,{})
    jobs=[c.get("deviceJob",digest([head,plan["test"],target])) for target in plan.get("rows",[])]
    devices=[]
    for target,job in zip(plan.get("rows",[]),jobs):
        if job and job["state"]=="passed" and job["commit"]==head:
            device=c.get("device",job["device"])
            if device and match(target,[device]):
                devices.append(device)
    checks=coverage(devices)
    checks["Matrix Complete"]=bool(jobs) and len(devices)==len(jobs)
    labels=[head+" · ".join(map(str,v)) for v in CASES]
    baselines=[x for x in c.all("baseline") if x["commit"]==head]
    current=[x for x in c.all("image") if x["commit"]==head]
    metrics=[x for x in c.all("metrics") if x["current"]["head"]==head]
    checks.update({"Image reference":bool(current) and all(any(all(b.get(k)==v for k,v in x.items()) for b in baselines) for x in current),
                   "Performance recorded":bool(metrics) and all(complete(x) for x in metrics),
                   "Keyboard logged":all(c.get("keyboard",k) for k in labels),
                   "Layout without findings":all(c.get("layout",k)==[] for k in labels),
                   "Screen reader logged":all(c.get("reader",k) for k in labels)})
    for doc in docs:
        owner=author(c.db,doc["taskId"],doc["version"])
        source=binding(c,doc)
        handoff=dict(schema="factory.handoff.v1",commit=head,author=owner,source=source,order=doc["sha256"],
                     questions=gate(c.db,doc),events=c.get("handoff",source,[]))
        checks["Worker handovers"]=bool(owner and not handoff["questions"] and validate(handoff)==4)
        checks["Independent decision"]=bool(owner and c.db.execute(
            "SELECT 1 FROM order_decisions WHERE task=? AND version=? AND sha=? AND head=? AND stage='review' AND verdict='approve' AND actor<>?",
            (doc["taskId"],doc["version"],doc["sha256"],head,owner)).fetchone())
        evidence=digest([metrics,current,baselines,[[c.get(k,v) for k in ("keyboard","reader","layout")] for v in labels]])
        data=dict(order=doc,commit=head,devices=jobs,checks=checks,handoff=handoff,evidence=evidence)
        ref=digest(data)
        if c.op=="record" and c.ref==ref:
            require(all(c.fields[k].strip() for k in ("DeviceEvidence","Handoff","ImageComparison","Assessment")))
            version(c,"flutterPilot",dict(ref=ref,report=data,commit=head,complete=all(checks.values()) and c.user["name"]!=owner,actor=c.user["name"],at=now(),notes=c.fields))
        yield report(doc["title"],data,head,*[k+(" · verified" if v else " · open") for k,v in checks.items()],
                     "Manually check physical device, worker handover, image deviation and independent review.",
                     actions=[choice("Store observations","record",ref,DeviceEvidence="Reference",Handoff="Evidence",
                                     ImageComparison="Derogation and correction",Assessment="Review with Restrictions")] if c.operator else [])
        for row in c.all("flutterPilot"):
            if row["ref"]==ref:
                yield report("Observation · "+row["actor"],row,str(row["notes"]))


def example(t):
    t.assertFalse(any(coverage([]).values()))
    t.assertTrue(all(coverage([dict(kind="Android",screen="a"),dict(kind="Web",screen="b")]).values()))
