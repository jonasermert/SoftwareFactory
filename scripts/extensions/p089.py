"""Phase 89 · Manage acceptance checklists and time-limited exceptions."""
import json
from pathlib import Path
import argparse
from .common import now,orders,digest,members,require,choice,report,card,Records
from scripts.approvals import author

TITLE = "Derogations"
RULES={"Integrity":False,"Hardware":False,"Rights":False,"Documentation":True,"Recommendation":True}


def valid(x,ref,people,stamp):
    return bool(x and RULES.get(x["rule"]) and x["policy"]==digest(RULES) and x["order"]==ref and
                x["expires"]>stamp and x["owner"]!=x.get("reviewer") and x["owner"] in people and
                people.get(x.get("reviewer")) in ("admin","operator"))


def panel(c):
    users=members(c)
    for d in orders(c):
        ref=d["sha256"]
        owner=author(c.db,d["taskId"],d["version"])
        if c.op=="request" and c.ref==ref:
            f=c.fields
            require(RULES.get(f["Rule"]) and f["Reason"].strip() and now()<int(f["Until"])<=now()+2592000)
            x=dict(rule=f["Rule"],owner=c.user["name"],policy=digest(RULES),order=ref,
                   expires=int(f["Until"]),reason=f["Reason"][:500],commit=d["commit"])
            c.save("waiver",digest(x),x)
        yield card(f"#{d['taskId']} · v{d['version']}",digest(RULES),
                   *[k+(" · Temporary derogation possible" if v else " · zwingend") for k,v in RULES.items()],
                   actions=[choice("Request for derogation","request",ref,Rule=[k for k,v in RULES.items() if v],
                    Reason="Reason",Until="Unix seconds")] if c.operator else [])
        for x in c.all("waiver"):
            if x["order"]!=ref:
                continue
            key=digest(x)
            independent=c.operator and c.user["name"] not in (owner,x["owner"])
            if c.op=="confirm" and c.ref==key:
                require(independent and not x.get("reviewer"))
                x["reviewer"]=c.user["name"]
                require(valid(x,ref,users,now()))
                c.save("waiver",key,x)
            yield report(x["rule"],x,x["reason"],"Effective" if valid(x,ref,users,now()) else "Open or expired",
                         "Exception does not change the measured value",actions=[choice("Independent confirmation","confirm",digest(x))]
                         if independent and not x.get("reviewer") else [])


def example(t):
    x=dict(order="v",owner="a",reviewer="b",policy=digest(RULES),rule="Documentation",expires=20)
    people={"a":"operator","b":"admin"}
    t.assertTrue(valid(x,"v",people,10))
    for changed in (dict(x,expires=1),dict(x,rule="Hardware"),dict(x,reviewer="a")):
        t.assertFalse(valid(changed,"v",people,10))


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("file",type=Path)
    item=json.loads(p.parse_args().file.read_text())
    print("Expired" if item["expires"]<=now() else "Check current permissions in the dashboard")
