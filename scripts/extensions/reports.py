"""Project-only snapshots for the read-only analysis panels."""
import json
from datetime import datetime, timezone
from types import SimpleNamespace
from scripts import ci_health
from scripts.access import Denied
from scripts.ops_core import require, card
from scripts.github_api import Problem
from .common import checkout, tree, manifest, report, now


def empty(**values):
    base=dict(tasks=[],runs=[],ci=[],tests=[],prs=[],orders=[],votes=[],authors={},usage=[],limits={},
              nodes=[],pairs={},receipts={},files={},spec={},head=None,project="",now=now(),group=None,
              today=datetime.now(timezone.utc).date().isoformat())
    base.update(values)
    return SimpleNamespace(**base)


def data(c,group):
    d=empty(project=c.key,group=group)
    db=c.db
    if group in (0,4):
        for i,state,title,rev,raw,milestone in db.execute("""SELECT t.id,t.state,t.title,t.revision,t.details,m.milestone
              FROM tasks t LEFT JOIN milestone_tasks m ON m.task=t.id WHERE t.project=? ORDER BY t.id""",(c.key,)):
            item=json.loads(raw)
            d.tasks.append(dict(item,id=i,state=state,title=title,revision=rev,milestone=milestone))
    if group in (1,2,5,6,9):
        d.runs=c.all("run")
    if group==2:
        d.ci=ci_health.observations(c)
    if group==3:
        d.tests=c.all("test")
        d.prs=c.all("pr")
    if group in (4,9):
        d.orders=[json.loads(r[0]) for r in db.execute("""SELECT w.document FROM work_orders w
            JOIN tasks t ON w.task=t.id WHERE t.project=? ORDER BY w.task,w.version""",(c.key,))]
        d.votes=[dict(r) for r in db.execute("""SELECT d.* FROM order_decisions d
            JOIN tasks t ON d.task=t.id WHERE t.project=? ORDER BY d.task,d.version,d.stage""",(c.key,))]
        if group==4:
            d.authors={r["target"]:r["actor"] for r in db.execute(
                "SELECT target,actor FROM audit WHERE action='task.order' ORDER BY id")}
    if group == 4:
        refs = {f"{v['task']}/v{v['version']}" for v in d.votes}
        d.authors = {k: v for k, v in d.authors.items() if k in refs}
    if group==5:
        d.usage=c.all("usage")
        d.limits={k:c.get("limit",k) for k in ("EUR","USD") if c.get("limit",k)}
    if group==6:
        d.nodes=c.all("machine")
        d.pairs={n["id"]:c.get("pair",n["id"],{}).get("state") for n in d.nodes}
    if group==9:
        d.receipts={j["id"]:c.get("receipt",j["id"]) for j in d.runs}
    if group in (7,8):
        root,d.head=checkout(c)
        require(root and d.head,"No audited checkout.")
        index=tree(root,d.head)
        prefix=c.store.projects[c.key].get("directory",".").strip("./")
        if prefix:
            prefix+="/"
        d.files={k[len(prefix):]:v for k,v in index.items() if k.startswith(prefix)}
        if group==7:
            d.spec=manifest(root,index,prefix+"pubspec.yaml")
    return d


# Inputs consumed by each evaluator, in phase order within its group.
SOURCES = (
    ("tasks",) * 10,
    ("runs",) * 10,
    ("ci",) * 8 + ("ci runs", "ci"),
    ("tests",) * 4 + ("prs tests", "tests", "tests", "tests", "prs", "prs"),
    ("orders votes", "orders votes", "votes", "votes", "authors votes", "votes",
     "orders tasks", "orders votes", "orders", "orders"),
    ("runs usage", "usage", "runs usage", "runs usage", "runs usage", "runs usage",
     "limits usage", "limits usage", "runs usage", "limits runs usage"),
    ("nodes", "nodes pairs", "nodes pairs", "nodes", "nodes pairs runs",
     "nodes runs", "runs", "pairs runs", "runs", "runs"),
    ("files spec", "files spec", "spec", "files", "files", "files spec", "spec",
     "files spec", "spec", "files spec"),
    ("files",) * 10,
    ("orders", "orders votes", "orders runs", "runs", "runs", "runs", "runs",
     "receipts runs", "runs", "orders votes runs receipts"),
)


def panel(c,group):
    from . import catalogue
    require(not c.op)
    try:
        snapshot=data(c,group)
    except (Denied,Problem):
        yield card("Test bench open","Check assignment, commit and manifest.")
        return
    for n,module in catalogue().items():
        if n<101 or (n-101)//10!=group:
            continue
        try:
            values=module.evaluate(snapshot)
            sources = SOURCES[group][(n - 101) % 10].split()
            # Expose empty inputs independently of findings. Avoid exposing
            # cross-project audit totals or file names.
            absent = [name for name in sources if not getattr(snapshot, name)]
            status = "Evaluation" if values else "No findings"
            if absent:
                status = "Empty data sources · " + ", ".join(absent)
            output=dict(schema="factory.analysis.v1",phase=n,project=c.key,at=snapshot.now,
                        head=snapshot.head,status=status,emptySources=absent,items=values)
            lines=[json.dumps(row,ensure_ascii=False) if not isinstance(row,str) else row for row in values[:40]]
            yield report(f"{n} · {module.TITLE}",output,module.GOAL,
                         f"{len(values)} Entries · Export completely" if values else None,
                         status,*lines)
        except (ValueError,TypeError,KeyError,AttributeError,IndexError,OverflowError,Denied,RecursionError):
            yield card(f"{n} · {module.TITLE}","Measurement incomplete · Check input data.")

