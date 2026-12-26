"""Phase 72 · Limiting the context per worker and justifying the selection."""
import json
from scripts.access import Denied
from .common import require,choice,card,orders,checkout,report,digest
from .p071 import validate

TITLE = "Worker context"


def select(sources,required,types,limit):
    require(type(limit) is int and 0<limit<=65536 and types and set(types)<={"md","txt"})
    unique={(v["path"],v["start"],v["end"]):v for v in sources}
    mandatory=set(required)
    missing=mandatory-{v["path"] for v in sources}
    rows=[]
    for _,v in sorted(unique.items(),key=lambda i:(i[1]["path"] not in mandatory,i[0])):
        need=v["path"] in mandatory
        reason="Required" if need else "Optional"
        if v["path"].split(".")[-1] not in types:
            reason="Typ locked"
        elif v["size"]>limit:
            reason="Too big"
        take=reason in ("Required","Optional")
        if take:
            limit-=v["size"]
        elif need:
            missing.add(v["path"])
        rows.append(dict(v,selected=take,reason=reason))
    return dict(blocked=sorted(missing),remaining=limit,items=rows)


def panel(c):
    if c.key not in c.store.shared:
        yield card("No access to project knowledge")
        return
    root,head=checkout(c)
    active={d["sha256"] for d in orders(c)}
    roles=sorted(a["name"] for a in c.store.agents)
    for data in c.all("sources"):
        if data["order"] not in active or data["commit"]!=head or not root or not validate(root,head,data):
            continue
        key=digest(data)
        if c.op=="set" and c.ref==key:
            role=c.fields["Role"]
            require(role in roles)
            policy=json.loads(c.fields["Rules JSON"])
            require(set(policy)=={"required","types","limit"})
            select(data["sources"],**policy)
            c.save("context",key+role,policy)
        yield card("Selection "+key[:12],"Size limit in UTF-8-Bytes. Compulsory paths first.",
            actions=[choice("Save rules","set",key,Role=roles,**{"Rules JSON":'{"required":["README.md"],"types":["md"],"limit":4096}'})] if c.operator else [])
        for role in roles:
            policy=c.get("context",key+role)
            if policy:
                value=select(data["sources"],**policy)
                value.update(role=role,source=key)
                yield report(role+" · "+("Locked" if value["blocked"] else "Ready"),value,
                    f"Rest · {value['remaining']} Bytes",digest(value),*value["blocked"],
                    *[f"{i['path']} · {i['size']} B · {i['reason']}" for i in value["items"]])


def example(t):
    x=dict(path="a.md",size=5,start=1,end=2)
    y=dict(x,path="z.txt")
    t.assertEqual(select([x,x,y],["z.txt"],["txt","md"],5),select([y,x],["z.txt"],["md","txt"],5))
    t.assertEqual(select([x,y],["a.md","z.txt","b"],["md"],4)["blocked"],["a.md","b","z.txt"])
