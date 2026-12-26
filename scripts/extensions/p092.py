"""Phase 92 · Manage disruptions with time, actions and status messages."""
from uuid import uuid4
from .common import card,choice,report,require,now,digest,members
from scripts.stability import create

TITLE = "Disturbances"
STAGES=["Investigation","Cause recognised","Observation","Fixed"]
COMPONENTS=["api","board","reports","catalog","scheduler","flutter"]


def stage_name(stage):
    return dict(zip(("Untersuchung", "Ursache erkannt", "Beobachtung", "Behoben"), STAGES)).get(stage, stage)


def severity_name(value):
    return {"gering": "low", "hoch": "high", "kritisch": "critical"}.get(value, value)


def public(row):
    row = dict(row, stage=stage_name(row["stage"]), severity=severity_name(row["severity"]))
    return {k:row[k] for k in ("component","severity","stage","published","at")}


def components(value):
    keys=list(dict.fromkeys(k.strip() for k in value.split(",")))
    require(keys and set(keys)<=set(COMPONENTS))
    return keys


def panel(c):
    if not c.admin:
        yield card("Disturbances · Administrator required")
        return
    f=c.fields
    if c.op=="new":
        keys=components(f["Component"])
        require(severity_name(f["Severity"]) in ("low","high","critical") and f["Account"] in members(c))
        key=uuid4().hex
        c.save("incident",key,dict(id=key,component=keys[0],components=keys,owner=f["Account"],severity=severity_name(f["Severity"]),
               stage=STAGES[0],start=now(),at=now(),notes=[],draft="",published=""))
    yield card("Incident history",actions=[choice("Creating an incident","new",Component="api,board,catalog,reports,scheduler,flutter · Separate the relevant abbreviations with comma",Severity=["low","high","critical"],Account=sorted(members(c)))])
    rows=c.all("incident")
    for row in rows:
        key=row["id"]
        if c.ref==key:
            require(f["token"]==digest(row) and not row.get("merged"))
            if c.op=="update":
                require(not row.get("end") and f["Internal"].strip())
                require(STAGES.index(f["Revision"]) in (STAGES.index(stage_name(row["stage"])),STAGES.index(stage_name(row["stage"]))+1))
                row.update(stage=f["Revision"],draft=f["Draft"][:400],at=now())
                row["notes"].append([now(),c.user["name"],f["Internal"][:1000]])
                if row["stage"]=="Fixed":
                    row["end"]=now()
                    row["task"]=create(c,key,"Follow-up · "+", ".join(row.get("components",[row["component"]])),
                        f"Duration {row['end']-row['start']} Seconds. Responsible person {row['owner']}. "+f["Internal"])
            elif c.op=="publish":
                require(row["draft"].strip() and f["Confirmation"]=="PUBLICATIONS")
                row["published"]=row["draft"]
                for i,component in enumerate(row.get("components",[row["component"]])):
                    c.save("bulletin",key if i==0 else key+"-"+component,public(dict(row,component=component,at=now())))
            elif c.op=="merge":
                parent=c.get("incident",f["Incident"])
                require(parent and parent["id"]!=key and not parent.get("merged") and not row["published"])
                require(not parent.get("end") and not row.get("end") and not row.get("children"))
                parent.setdefault("children",[]).append(key)
                parent["components"]=list(dict.fromkeys(parent.get("components",[parent["component"]])+row.get("components",[row["component"]])))
                parent["notes"].append([now(),c.user["name"],"Reunited · "+key])
                c.save("incident",parent["id"],parent)
                row["merged"]=parent["id"]
            c.save("incident",key,row)
        actions=[]
        fixed={"token":digest(row)}
        if not row.get("merged"):
            if not row.get("end"):
                actions.append(choice("Save update","update",key,fixed,Revision=STAGES[STAGES.index(stage_name(row["stage"])):STAGES.index(stage_name(row["stage"]))+2],
                                      Internal="Internal impact",Draft="Public draft"))
            if row["draft"]:
                actions.append(choice("Publicly release","publish",key,fixed,Confirmation="PUBLICATIONS"))
            other=[r["id"] for r in rows if r["id"]!=key and not r.get("merged") and not r.get("end")]
            if other and not row["published"] and not row.get("end") and not row.get("children"):
                actions.append(choice("Connect multiple messages","merge",key,fixed,Incident=other))
        yield report(", ".join(row.get("components",[row["component"]]))+" · "+stage_name(row["stage"]),row,key,severity_name(row["severity"]),row["owner"],str(row["notes"]),
            "Draft · "+row["draft"],"Approved · "+row["published"],row.get("merged"),
            f"Duration {row['end']-row['start']} s · Task #{row['task']}" if row.get("end") else None,actions=actions)


def example(t):
    t.assertEqual(components("api, board,api"),["api","board"])
    x=dict(component="api",severity="high",stage=STAGES[0],published="Check",at=1,notes=["private note"],draft="Internal")
    t.assertNotIn("private note",str(public(x)))
    t.assertNotIn("Internal",str(public(x)))
