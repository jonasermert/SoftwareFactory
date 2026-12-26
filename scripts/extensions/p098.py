"""Phase 98 · Acceptance a real package migration across multiple consumers."""
from .common import report,card,choice,digest,version,now,require
from .p081 import catalog,links

TITLE = "Package pilot"


def ready(results):
    return len(results)>=2 and all(r and r.get("base")==r.get("candidate")=="passed" for r in results.values())


def sdk_ready(sdk):
    if not sdk:
        return False
    for side in ("base","target"):
        stages=sdk.get(side) or {}
        if any(stages.get(k)!="passed" for k in ("resolution","analysis","tests")) or stages.get("build","passed")!="passed":
            return False
    return True


def panel(c):
    projects=catalog(c)
    keys=sorted({e["consumer"] for e in links(projects) if e["provider"]==c.key and e["direct"] and not e["conflict"]})
    if len(keys)<2:
        yield card("Two distinct consumers required",*keys)
        return
    head=projects[c.key]["commit"]
    targets={k:projects[k]["commit"] for k in keys}
    results={}
    for k,commit in targets.items():
        ref=digest(dict(consumer=k,provider=c.key,consumerHead=commit,providerHead=head))
        results[k]=c.get("consumer",ref)
        yield report(k,results[k],commit,str(results[k]) if results[k] else "Missing or obsolete")
    campaigns=[v for v in c.all("migration") if v["plan"]["package"]==head and
               {k:t["head"] for k,t in v["plan"]["targets"].items()}==targets]
    data=dict(commit=head,consumers=targets,results=results,api=c.get("api",head),sdk=c.get("sdk",head),plans=campaigns)
    reviews={}
    for project,commit in {**targets,c.key:head}.items():
        rows=c.db.execute("""SELECT d.task,d.version,d.actor,d.evidence FROM order_decisions d
          JOIN tasks t ON t.id=d.task JOIN work_orders w ON w.task=d.task AND w.version=d.version
          WHERE t.project=? AND d.head=? AND d.verdict='approve' AND d.stage='review'
          AND d.version=(SELECT max(version) FROM work_orders WHERE task=d.task)
          AND t.revision=json_extract(w.document,'$.taskRevision') AND d.sha=json_extract(w.document,'$.sha256')""",(project,commit))
        from scripts.approvals import author
        reviews[project]=[dict(task=r["task"],version=r["version"],proof=digest(dict(r))) for r in rows
                          if r["evidence"].strip() and author(c.db,r["task"],r["version"]) not in (None,r["actor"])]
    data["reviews"]=reviews
    token=digest(data)
    valid=ready(results) and data["api"] and any(r["base"] for r in data["api"].get("changes",[])) and sdk_ready(data["sdk"]) and campaigns and all(reviews.values())
    if c.op=="record" and c.ref==token and valid:
        require(c.fields["Review"].strip() and c.fields["Rollback"].strip())
        version(c,"packagePilot",dict(ref=token,commit=head,actor=c.user["name"],at=now(),notes=c.fields))
    yield report("Package pilot",data,head,"Manual review pending" if valid else "Blocked · API, SDK, plan, reviews and tests",*[k+" · Review is missing" for k,v in reviews.items() if not v],
                 actions=[choice("Documentation of the review","record",token,Review="Independent auditing",Rollback="Reference to the fallback test")] if valid and c.operator else [])
    for row in c.all("packagePilot"):
        if row["ref"]==token:
            yield report(row["actor"],row,str(row["notes"]))


def example(t):
    stages=dict(resolution="passed",analysis="passed",tests="passed")
    t.assertFalse(sdk_ready(dict(base=stages,target=dict(stages,tests="failed"))))
    t.assertTrue(sdk_ready(dict(base=stages,target=stages)))
    ok=dict(base="passed",candidate="passed")
    t.assertFalse(ready({"a":ok,"b":None}))
    t.assertTrue(ready({"a":ok,"b":ok}))
