"""Phase 90 · Introduce personal inbox for queries and clearances."""
from datetime import datetime,timezone
from .common import orders,card,choice,digest,now,members,require
from .p073 import gate
from .p089 import valid

TITLE = "My inbox"


def key(user,ref,source):
    return digest([user,ref,source])


def panel(c):
    user=c.user["name"]
    entries={}
    people=members(c)
    for d in orders(c):
        ref=d["sha256"]
        assignment=c.get("assignment",ref)
        if assignment and user in assignment["people"] and c.user["role"] in ("admin","operator"):
            entries[key(user,ref,digest(assignment))]=(d,"Review assignment",assignment["due"])
        for q in gate(c.db,d):
            entries[key(user,ref,q)]=(d,q,0)
        for x in c.all("waiver"):
            if valid(x,ref,people,now()) and user in (x.get("reviewer"),x["owner"]) and x["expires"]<=now()+172800:
                entries[key(user,ref,digest(x))]=(d,"Derogation · "+x["rule"],x["expires"])
    if c.op:
        require(c.ref in entries and c.op in ("read","done","defer","open"))
        c.save("inbox",c.ref,dict(state=c.op,until=now()+86400 if c.op=="defer" else 0))
    unread=0
    cards=[]
    for ident,(d,source,due) in entries.items():
        state=c.get("inbox",ident,{}).get("state","open")
        if state=="defer" and c.get("inbox",ident)["until"]<=now():
            state="open"
        unread+=int(state=="open")
        cards.append(card(f"#{d['taskId']} · v{d['version']}",source,state,
                     "Due · "+(datetime.fromtimestamp(due,timezone.utc).strftime("%d.%m.%Y %H:%M UTC") if due else "open"),d["commit"],
                     url=f"https://github.com/{d['repository']}/issues/{d['issue']}",
                     actions=[choice(label,op,ident) for op,label in
                     [("read","Read"),("defer","Morgen"),("done","Done"),("open","Open again")]] if c.operator else []))
    yield card(f"{unread} unread · {len(cards)} Processes",user)
    yield from cards


def example(t):
    t.assertNotEqual(key("a","v","review"),key("b","v","review"))
    t.assertNotEqual(key("a","v","review"),key("a","v2","review"))
    t.assertEqual(key("a","v","review"),key("a","v","review"))
