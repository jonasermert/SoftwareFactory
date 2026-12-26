"""Short lived, single-use enrollment bound to one node and project."""
import hmac
import secrets
import time
from scripts.access import Denied,audit,digest
from scripts.ops_core import require,button,card,Records
from scripts.machines import capabilities, heartbeat

LIFETIME=180


def log(r,ident,actor,event):
    audit(r.db,actor,"node."+event,r.key+"/"+ident)


def issue(r,ident,actor,now):
    node=r.get("machine",ident)
    require(node and node["state"]=="active")
    require(r.get("pair",ident,{}).get("state") not in ("connected","pending"),
            "Previous connection first revoked.")
    code=secrets.token_urlsafe(32)
    r.save("pair",ident,dict(state="invited",invitation=digest(code),expires=now+LIFETIME))
    log(r,ident,actor,"invite")
    return code


def admin(r,ident,actor,op,mark,now):
    pair=r.get("pair",ident)
    require(pair)
    if op=="confirm":
        require(pair["state"]=="pending" and pair["expires"]>now and pair["mark"]==mark)
        pair["state"]="connected"
    elif op=="revoke":
        pair=dict(state="revoked")
    else:
        raise Denied()
    r.save("pair",ident,pair)
    log(r,ident,actor,op)


def exchange(store,db,data,now):
    project,ident,token=(data.get(k) for k in ("project","node","token"))
    require(all(isinstance(v,str) and 1<=len(v)<=128 for v in (project,ident,token)))
    require(project in store.projects and store.projects[project].get("available",True))
    r=Records(db,project)
    pair=r.get("pair",ident)
    node=r.get("machine",ident)
    if not pair or not node or node["state"]!="active" or len(token)<40:
        raise Denied()
    op=data.get("op")
    if op=="accept":
        code=data.get("code")
        if (pair["state"]!="invited" or now>=pair["expires"] or not isinstance(code,str)
                or not hmac.compare_digest(pair["invitation"],digest(code))):
            raise Denied()
        if "capabilities" in data:
            caps=capabilities(data["capabilities"])
            node.update(caps)
            node["free"]=min(node["free"],caps["slots"])
        pair=dict(state="pending",expires=pair["expires"],credential=digest(token),mark=digest(token)[:16])
        r.save("pair",ident,pair)
        node.update(verified=False,seen=0)
        r.save("machine",ident,node)
        log(r,ident,ident,"accepted")
        return {"mark":pair["mark"]}
    if pair["state"]!="connected" or not hmac.compare_digest(pair["credential"],digest(token)):
        raise Denied()
    if op=="heartbeat":
        heartbeat(node,data,now)
        caps=capabilities(data["capabilities"])
        if any(caps[k]!=node[k] for k in caps):
            node.update(caps,verified=False)
        node.update(seen=now,free=min(node["slots"],node["free"]))
        r.save("machine",ident,node)
        return dict(state="connected",verified=node["verified"])
    from scripts.scheduling import protocol
    return protocol(store,r,node,data,now)


def endpoint(store,data):
    try:
        with store.access.transaction() as db:
            return exchange(store,db,data,int(time.time()))
    except (ValueError,TypeError,KeyError,AttributeError,OverflowError) as exc:
        raise Denied() from exc


def panel(c):
    c.access(admin=True)
    now=int(time.time())
    if c.op=="invite":
        code=issue(c,c.ref,c.user["name"],now)
        yield card("Unique code · 3 Minutes","Only transferred via a protected channel to your own computer.",code)
    elif c.op:
        admin(c,c.ref,c.user["name"],c.op,c.fields.get("mark"),now)
    for n in c.all("machine"):
        if n["state"]=="removed":
            continue
        ident=n["id"]
        pair=c.get("pair",ident,{"state":"offline"})
        state=pair["state"]
        if state in ("pending","invited") and now>=pair["expires"]:
            state="expired"
        actions=[]
        if state in ("offline","revoked","invited"):
            actions.append(button("Create an invitation","invite",ident))
        if state=="pending":
            actions.append(dict(button("Confirming fingerprint","confirm",ident),fixed={"mark":pair["mark"]}))
        if state not in ("offline","revoked"):
            actions.append(button("Revoke","revoke",ident))
        events=c.db.execute("""SELECT created,action FROM audit WHERE target=? AND action LIKE 'node.%'
            ORDER BY id DESC LIMIT 10""",(c.key+"/"+ident,))
        yield card(n["name"]+" · "+state,ident,"Fingerprint · "+pair["mark"] if state=="pending" else None,
                   *[t+" UTC · "+a for t,a in events],actions=actions)
