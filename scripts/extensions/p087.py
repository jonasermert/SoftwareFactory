"""Phase 87 · Assign reviews based on changed areas and available people."""
from collections import Counter
import json
from scripts.approvals import author
from .common import members,choice,require,orders,checkout,card,digest,now
from .p086 import active

TITLE = "Review assignment"


def candidates(paths,rows,people,owner,load,stamp):
    options=set()
    for path in paths:
        matches=[row for row in rows if path.startswith(row["area"])]
        if not matches:
            return []
        best=max(matches,key=lambda r:len(r["area"]))
        user=active(best,people,stamp)
        if not user or user==owner or people.get(user) not in ("admin","operator"):
            return []
        options.add(user)
    return sorted(options,key=lambda k:(load[k],k))


def panel(c):
    _,head=checkout(c)
    users=members(c)
    work=Counter(who for r in c.all("assignment") for who in r["people"] if not c.get("closed",r["ref"]))
    for d in orders(c):
        ref=d["sha256"]
        if head!=d["commit"]:
            yield card(f"#{d['taskId']} · Head modified")
            continue
        owner=author(c.db,d["taskId"],d["version"])
        if c.op=="paths" and c.ref==ref:
            paths=json.loads(c.fields["Paths JSON"])
            require(type(paths) is list and all(type(p) is str and ".." not in p and not p.startswith("/") for p in paths))
            c.save("paths",ref,paths)
        paths=c.get("paths",ref,[])
        options=candidates(paths,c.all("ownership"),users,owner,work,now()) if owner else []
        token=digest([ref,paths,options])
        if c.op=="assign" and c.ref==token:
            require(options)
            c.save("assignment",ref,dict(ref=ref,head=head,people=options,paths=paths,due=now()+172800))
        row=c.get("assignment",ref)
        actions=[choice("Proposal for a proposal","paths",ref,**{"Paths JSON":'["lib/main.dart"]'})]
        if options:
            actions.append(choice("Locally assigned","assign",token))
        yield card(f"#{d['taskId']} · v{d['version']}",head,*paths,
            "Proposal for a proposal · "+", ".join(f"{p} ({work[p]} open)" for p in options) if options else "Locked · Independent jurisdiction is missing",
            "Associated" if row and row["paths"]==paths and set(row["people"])==set(options) else None,
            actions=actions if c.operator else [])


def example(t):
    rows=[dict(area="ui/",owner="a",backup=None,until=0)]
    t.assertFalse(candidates(["ui/a"],rows,{"a":"admin"},"a",Counter(),0))
    t.assertEqual(candidates(["ui/a"],rows,{"a":"operator"},"b",Counter(),0),["a"])
