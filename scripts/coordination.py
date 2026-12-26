import json
from scripts import campaign, pilot, work_orders
from scripts.ops_core import Records, card, button, require
from scripts.policy import ROOT
from scripts.stability import create

MANIFEST=ROOT/"campaigns/regression-pilot.yaml"


def evaluate(items, rows, allowed, heads):
    complete=set()
    bindings={}
    for item in items:
        key=item["project"]
        if key not in allowed:
            continue
        row=rows.get(key,{})
        deps=item["after"]
        status=row.get("status","Detection missing")
        if not set(deps)<=allowed:
            status="Previous Previous post not released"
        elif not set(deps)<=complete:
            status="Waiting for predecessors"
        elif not row.get("head") or heads.get(key)!=row["head"]:
            status="Commit missing or obsolete"
        elif status=="accepted":
            complete.add(key)
        elif status in ("review-required","spec-unapproved"):
            status="Review is missing"
        bindings[key]=work_orders.digest([item,row.get("head"),row.get("reportHash"),status,
                                           [bindings.get(d) for d in deps]])
        yield item,status,bindings[key]


def panel(c):
    try:
        items=campaign.plan(MANIFEST)
    except (ValueError,TypeError,KeyError):
        yield card("Manifest blocked","Cycle or invalid project. Checking project registers and dependencies.")
        return
    allowed={i["project"] for i in items if i["project"] in c.store.projects
             and (c.admin or i["project"] in c.user["projects"])}
    pilot.tables(c.db)
    saved=c.db.execute("SELECT payload FROM pilot_state WHERE id=1").fetchone()
    data=json.loads(saved[0]) if saved else {}
    rows={}
    if data.get("binding")==pilot.fingerprint(items):
        rows={r["project"]:r for r in pilot.view(c.db,data)["projects"]}
    heads={k:work_orders.checkout(c.store.overview,k,c.store.projects[k]) for k in allowed}
    nodes=list(evaluate(items,rows,allowed,heads))
    if c.op:
        c.access()
        require(c.op=="prepare")
    edges=[dep+" → "+i["project"] for i,_,_ in nodes for dep in i["after"] if dep in allowed]
    yield card("Dependencies",*(edges or ["No visible connections"]))
    prepared=False
    for pos,(item,status,token) in enumerate(nodes,1):
        key=item["project"]
        actions=[]
        links=Records(c.db,key)
        task=links.get("linked",token)
        ready=status in ("spec-only","implementation","ready-for-human","revise")
        if ready and c.operator and not task and c.key==key:
            if c.op and c.ref==token:
                task=create(c,token,"Pilot test · "+key,
                            f"PR #{item['pr']} · {heads[key]}\n"+item["scope"])
                prepared=True
            else:
                actions.append(button("Preparation of the test","prepare",token))
        yield card(f"{pos}. {key} · {status}",f"{item['branch']} → {item['base']} · PR #{item.get('pr','–')}",
                   "Predecessors · "+(", ".join(d for d in item["after"] if d in allowed) or "–"),
                   "Revision · "+(heads[key] or "unknown"),f"Task #{task}" if task else None,
                   "Selecting this project" if ready and key!=c.key else None,
                   actions=actions,url=f"https://github.com/{item['repository']}/pull/{item['pr']}" if item.get("pr") else None)
    if c.op:
        require(prepared,"Changes in the campaign status.")
