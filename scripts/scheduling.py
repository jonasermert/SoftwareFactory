"""One selected node, explicit pull, no automatic failover after start."""
import json
import secrets
import time
from scripts import budgets,machines
from scripts.access import Denied
from scripts.ops_core import Context,ACTIVE,eligible,require,button,card,STATES,finish
from scripts.work_orders import digest

LEASE=120


def request(job):
    return dict(project=job["project"],actions=job["checks"],sdks={"git":""},**job.get("target",{}))


def slots(r,node):
    return sum(1 for job in r.all("run") if job.get("node")==node["id"] and job["state"] in ACTIVE)


def release(r,job):
    node=r.get("machine",job["node"])
    node["free"]=max(0,node["slots"]-slots(r,node)+1)
    r.save("machine",node["id"],node)


def expire(r,now):
    for job in r.all("run"):
        if job["state"] not in ("remote","leased") or job["until"]>now:
            continue
        if job["state"]=="leased":
            release(r,job)
            job.update(state="waiting",reason="Reservation expired before departure.")
            for k in ("node","offer","lease","until"):
                job.pop(k,None)
            r.db.execute("DELETE FROM operations WHERE project=? AND kind='usage' AND id=?",(r.key,job["id"]))
        else:
            job.update(state="interrupted",reason="Start confirmed, result missing.")
        r.save("run",job["id"],job)


def faults(r,node,job,now):
    n=dict(node,free=min(node["free"],node["slots"]-slots(r,node)))
    issues=machines.reasons(n,request(job),now)
    if r.get("pair",node["id"],{}).get("state")!="connected":
        issues.append("No confirmed link")
    try:
        budgets.verify(r,job)
    except Denied as exc:
        issues.append(exc.reason)
    if job.get("expectedProfile"):
        issues.append("Retry requires the original local environment")
    return issues


def operator(store,r,job):
    account=r.db.execute("SELECT * FROM accounts WHERE name=? AND enabled=1",(job["issuer"],)).fetchone()
    require(account and (account["role"]=="admin" or
            account["role"]=="operator" and r.key in json.loads(account["projects"])),"Withdrawal of the authorisation.")
    return Context(store,r.db,dict(account),r.key,{})


def protocol(store,r,node,data,now):
    expire(r,now)
    ident=data.get("run")
    require(isinstance(ident,str))
    job=r.get("run",ident)
    require(job and job.get("offer")==node["id"])
    if data["op"]=="claim":
        require(job["state"] in ("waiting","blocked") and not faults(r,node,job,now))
        eligible(operator(store,r,job),job)
        budgets.reserve(r,job)
        job.update(state="leased",node=node["id"],lease=secrets.token_hex(24),until=now+LEASE,reason="")
        node["free"]-=1
        r.save("machine",node["id"],node)
        r.save("run",ident,job)
        return {k:job[k] for k in ("id","head","task","version","sha","checks","lease","until")}
    require(job.get("node")==node["id"] and job.get("lease") and job["lease"]==data.get("lease"))
    if data["op"]=="begin":
        usage=r.get("usage",ident)
        require(usage and usage["reserved"])
        limit=r.get("limit",usage["currency"])
        if limit:
            seconds,cents,unknown=budgets.totals(r,usage["currency"])
            require(not unknown and seconds<=limit["seconds"] and cents<=limit["cents"],"Limit changed.")
        require(job["state"]=="leased" and job["until"]>now and node["verified"]
                and now-node["seen"]<machines.TTL and not machines.reasons(dict(node,free=1),request(job),now))
        eligible(operator(store,r,job),job)
        job.update(state="remote",started=now,until=now+LEASE)
        r.save("run",ident,job)
        return {"state":"remote"}
    from scripts.recovery import reconcile
    return reconcile(r,job,node,data)


def panel(c):
    now=int(time.time())
    expire(c,now)
    require(c.op in ("","target","offer","withdraw"))
    if c.op:
        c.access()
        job=c.get("run",c.ref)
        require(job)
        if c.op=="withdraw":
            require(job["state"]=="leased")
            release(c,job)
            job["actual"]=0
            finish(c,job,"cancelled")
        else:
            require(job["state"] in ("waiting","blocked"))
            eligible(c,job)
            if c.op=="target":
                os,arch=c.fields["System"],c.fields["Architecture"]
                require(os in ("Linux","Darwin","Windows") and arch in ("arm64","amd64"))
                job.update(target=dict(os=os,arch=arch),offer=None)
            else:
                node=c.get("machine",c.fields["node"])
                require(node and job.get("target") and not faults(c,node,job,now))
                require(c.fields["preview"]==digest([job,node]),"Selection changed.")
                job.update(offer=node["id"],issuer=c.user["name"],state="waiting",reason="")
            c.save("run",job["id"],job)
    for job in c.all("run"):
        ident=job["id"]
        buttons=[]
        if job["state"]=="leased" and c.operator:
            buttons.append(button("Cancel reservation","withdraw",ident))
        if job["state"] in ("waiting","blocked") and c.operator:
            buttons.append(button("Testing objective","target",ident,{"System":["Linux","Windows","Darwin"],
                                                              "Architecture":["amd64","arm64"]}))
        yield card(ident,STATES[job["state"]],job.get("reason"),
                   "Machine · "+str(job.get("offer") or "–"),"Expiry (Unix)) · "+str(job.get("until","–")),
                   str(job.get("target","Open target")),actions=buttons)
        if job["state"] not in ("waiting","blocked") or not job.get("target"):
            continue
        for node in c.all("machine"):
            if node["state"]=="removed":
                continue
            issues=faults(c,node,job,now)
            actions=[] if issues or not c.operator else [dict(button("Provide for collection","offer",ident),
                fixed={"node":node["id"],"preview":digest([job,node])})]
            yield card(node["name"]+" · "+ident,*(issues or ["Suitable · Git available"]),actions=actions)
