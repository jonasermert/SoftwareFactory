"""Comparable test series, scoped to one project."""
import json
import re
from collections import defaultdict

from scripts.ops_core import require, card, button
from scripts.tasks import DEFAULT, validate
from scripts.work_orders import digest


def name(value):
    require(isinstance(value,str) and re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.+ -]{0,95}",value))
    return value


def sha(value):
    require(isinstance(value,str) and re.fullmatch("[a-f0-9]{40}",value))
    return value


def parse(row):
    require(type(row) is dict and row["result"] in ("passed","failed","cancelled","incomplete"))
    return dict({k:name(row[k]) for k in ("test","platform","sdk","run","result")},commit=sha(row["commit"]))


def series(rows):
    groups=defaultdict(dict)
    for r in rows:
        if r["result"] in ("passed","failed"):
            key=tuple(r[k] for k in ("test","commit","platform","sdk"))
            groups[key][r["run"]]=r["result"]
    result={}
    for key,hits in groups.items():
        failures=list(hits.values()).count("failed")
        if failures and len(hits)>1:
            result[digest(key)]=dict(test=key[0],commit=key[1],platform=key[2],sdk=key[3],
                unstable=failures<len(hits),failures=failures,hits=hits)
    return result


def create(c,ref,title,description):
    c.access()
    existing=c.get("linked",ref)
    if existing:
        return existing
    details=dict(DEFAULT,description=description[:6000])
    validate(details,c.store.board.agents)
    task=c.db.execute("INSERT INTO tasks(project,title,details) VALUES(?,?,?)",
        (c.key,title[:140],json.dumps(details))).lastrowid
    c.db.execute("INSERT INTO task_events(task,kind,message) VALUES(?,?,?)",(task,"created","Operations · "+ref))
    c.save("linked",ref,task)
    return task


def panel(c):
    if c.op:
        c.access()
        require(c.op in ("import","preview","create"))
    if c.op=="import":
        raw=json.loads(c.fields["Test series JSON"])
        require(isinstance(raw,list) and 0<len(raw)<=200)
        for obj in raw:
            row=parse(obj)
            ident=digest([row[k] for k in ("test","run","sdk","platform","commit")])
            require(c.get("test",ident,row)==row,"Objection in the same run ID.")
            c.save("test",ident,row)
    if c.operator:
        yield card("Reading the results","Only complete individual results count. For each test and run exactly one result.",
                   actions=[button("Import","import",fields={"Test series JSON":"List according to docs/phase-55.md"})])
    groups=series(c.all("test"))
    for ref,item in groups.items():
        label="Potentially unstable" if item["unstable"] else "Recurrent error"
        lines=[item["commit"],item["platform"]+" · "+item["sdk"],
               f"{item['failures']} Error in {len(item['hits'])} Runs",
               *[k+" · "+v for k,v in item["hits"].items()]]
        title=label+" · "+item["test"]
        actions=[]
        if c.op=="create" and c.ref==ref:
            require(c.fields.get("preview")==digest(item),"Series modified.")
            create(c,ref,title,"\n".join(lines))
        task=c.get("linked",ref)
        if task:
            lines.append(f"Linked task #{task}")
        elif c.operator:
            if c.op=="preview" and c.ref==ref:
                lines.append("Preview · Taking titles and references into a local task?")
                actions.append(dict(button("Creating a task","create",ref),fixed={"preview":digest(item)}))
            else:
                actions.append(button("Preparing the task","preview",ref))
        yield card(title,*lines,actions=actions)
    if not groups:
        yield card("No comparable series of errors")
