"""Phase 88 · Linking review notes to specific code changes."""
import re
from uuid import uuid4
from scripts.stability import sha
from .common import Records,card,choice,digest,require,checkout,orders,now,tree,blob

TITLE = "Review threads"


def gate(db,doc):
    return ["Obligatory results · "+t["id"][:10] for t in Records(db,doc["project"]).all("thread")
            if t.get("order")==doc.get("sha256") and t["task"]==doc["taskId"] and t["head"]==doc["commit"] and t["required"] and not t["done"]]


def anchor(root,base,head,path,side,start,end):
    require(side in ("base","head") and 0<start<=end<start+80)
    require(re.fullmatch(r"[a-zA-Z0-9_./-]+",path) and ".." not in path)
    index=tree(root,base if side=="base" else head)
    rows=blob(root,index,path).splitlines()
    require(end<=len(rows))
    return digest(rows[start-1:end])


def panel(c):
    root,head=checkout(c)
    docs={str(d["taskId"]):d for d in orders(c) if d["commit"]==head}
    if root and docs and c.operator:
        yield card("New note",head,actions=[choice("Opening the Thread","new",Order=list(docs),Baseline="SHA",
            Path="lib/main.dart",Page=["base","head"],From="1",Until="3",Type=["Required","Note"],Text="Finding")])
    f=c.fields
    if c.op=="new":
        doc=docs[f["Order"]]
        base=sha(f["Baseline"])
        sha(head)
        code=anchor(root,base,head,f["Path"],f["Page"],int(f["From"]),int(f["Until"]))
        ident=uuid4().hex
        require(f["Type"] in ("Required","Note"))
        require(f["Text"].strip() and len(f["Text"])<=2000)
        c.save("thread",ident,dict(id=ident,repository=doc["repository"],task=doc["taskId"],head=head,base=base,order=doc["sha256"],
               path=f["Path"],side=f["Page"],start=f["From"],end=f["Until"],required=f["Type"]=="Required",
               digest=code,done=False,events=[[c.user["name"],now(),f["Text"]]]))
    for decision in c.all("threadDecision"):
        yield card("Decision · "+decision["stage"],decision["head"],decision["verdict"],*decision["threads"])
    for row in c.all("thread"):
        key=digest(row)
        stale=head!=row["head"] or row["order"] not in [v["sha256"] for v in docs.values()]
        if c.op=="reply" and c.ref==row["id"]:
            require(not stale and f["token"]==key and 0<len(f["Text"].strip())<=2000,"Thread changed or outdated.")
            require(f["Action"] in ("Answer","Resolve","Reopen"))
            if f["Action"]!="Answer":
                row["done"]=f["Action"]=="Resolve"
            row["events"].append([c.user["name"],now(),f["Action"]+" · "+f["Text"]])
            c.save("thread",row["id"],row)
        yield card(("Required" if row["required"] else "Note")+" · "+row["id"][:10],
                   "Stale" if stale else "Done" if row["done"] else "Open",
                   row.get("repository",c.store.projects[c.key]["repository"]),row["base"]+" → "+row["head"],f"{row['path']} · {row['side']} · {row['start']}–{row['end']}",
                   *[f"{a} · {n} · {text}" for a,n,text in row["events"]],
                   actions=[choice("Save","reply",row["id"],dict(token=digest(row)),Action=["Answer","Resolve","Reopen"],Text="Answer")] if not stale and c.operator else [])


def example(t):
    from unittest.mock import patch
    with patch.object(Records,"all",return_value=[dict(id="abc",task=7,required=True,done=False,head="a")]):
        t.assertEqual(len(gate(None,dict(project="x",taskId=7,commit="a"))),1)
        t.assertFalse(gate(None,dict(project="x",taskId=7,commit="b")))
        t.assertFalse(gate(None,dict(project="x",taskId=7,commit="a",sha256="new")))
