"""Shared scoped reads and immutable version storage."""
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import yaml
from scripts.access import Denied
from scripts import work_orders
from scripts.desktop_checkouts import git
from scripts.github_api import Problem
from scripts.ops_core import Records, button, card, require
from scripts.work_orders import digest


def orders(c):
    return [work_orders.version_at(c.db, row[0]) for row in c.db.execute(
        "SELECT DISTINCT t.id FROM tasks t JOIN work_orders w ON w.task=t.id WHERE t.project=? ORDER BY t.id", (c.key,))]


def document(c, task):
    match=next((d for d in orders(c) if str(d["taskId"])==str(task)),None)
    require(match,"Order not available.")
    return match


def version(c, kind, value):
    ref=digest(value)
    if not c.get(kind,ref):
        c.save(kind,ref,value)
    return ref


def choice(label,op,ref="",fixed=None,**fields):
    return dict(button(label,op,str(ref),fields),fixed=fixed or {})


def report(title,data,*lines,**kwargs):
    return card(title,*lines,export=json.dumps(data,ensure_ascii=False,indent=2,allow_nan=False),**kwargs)


def json_field(c,key="Enter JSON"):
    result=json.loads(c.fields[key])
    require(type(result) is dict)
    return result


def checkout(c):
    path=c.store.overview.links.links().get(c.key)
    if not path:
        return None,None
    sha=work_orders.checkout(c.store.overview,c.key,c.store.projects[c.key])
    return (Path(path),sha) if sha else (None,None)


def tree(root,head):
    require(head and re.fullmatch("[0-9a-f]{40}",head),"Working copy missing.")
    records={}
    for entry in git(root,"ls-tree","-rlz",head).split("\0"):
        if not entry:
            continue
        meta,path=entry.split("\t",1)
        mode,kind,oid,size=meta.split()
        records[path]=dict(mode=mode,oid=oid,size=int(size) if size.isdigit() else 0)
    return records


def blob(root,index,path,limit=262144):
    info=index.get(path)
    require(info and info["mode"] in ("100644","100755") and info["size"]<=limit,"File missing or blocked.")
    return git(root,"cat-file","blob",info["oid"])


def manifest(root,index,path):
    try:
        obj=yaml.safe_load(blob(root,index,path))
        require(type(obj) is dict)
        return obj
    except yaml.YAMLError:
        raise Denied(400,"Manifesto invalid.")


def now():
    return int(datetime.now(timezone.utc).timestamp())


def allowed(c,key):
    return key in c.store.projects and c.store.projects[key].get("available",True) and (
        c.admin or key in c.user["projects"])


def members(c):
    return {n:r for n,r,p in c.db.execute("SELECT name,role,projects FROM accounts WHERE enabled=1")
            if r=="admin" or c.key in json.loads(p)}
