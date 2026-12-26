"""Persist unsent receipts locally. Reconcile only confirmed facts."""
from contextlib import closing
import json
import sqlite3
import time

from scripts import isolated_check, scheduling
from scripts.access import audit
from scripts.ops_core import require,card,button,enqueue,finish,STATES
from scripts.work_orders import digest


class Outbox:
    def __init__(self,path):
        self.path=path
        require(not path.is_symlink())
        with closing(sqlite3.connect(path)) as db,db:
            db.execute("CREATE TABLE IF NOT EXISTS pending(id TEXT PRIMARY KEY,body TEXT)")

    def add(self,event):
        with closing(sqlite3.connect(self.path)) as db,db:
            db.execute("INSERT OR IGNORE INTO pending VALUES(?,?)",(digest(event),json.dumps(event)))

    def flush(self,send):
        known=send({"op":"sync"})
        cancel=known["cancel"]
        with closing(sqlite3.connect(self.path)) as db:
            for ident,raw in db.execute("SELECT id,body FROM pending ORDER BY rowid").fetchall():
                if ident not in known["received"]:
                    reply=send(dict(json.loads(raw),event=ident))
                    require(reply["event"]==ident)
                    cancel=cancel or reply["cancel"]
                with db:
                    db.execute("DELETE FROM pending WHERE id=?",(ident,))
        return cancel


def reconcile(r,job,node,data):
    action=data["op"]
    received=job.setdefault("received",[])
    if action=="sync":
        return {"received":received,"cancel":bool(job.get("cancel"))}
    require(action in ("progress","result","stopped"))
    fields={"progress":["step","value"],"result":["packet"],"stopped":["reason"]}[action]
    ident=digest(dict({k:data[k] for k in fields},op=action))
    require(data["event"]==ident)
    if ident not in received:
        require(job["state"] in ("remote","interrupted") and not job.get("late"))
        if action=="progress":
            k,value=data["step"],data["value"]
            require(k in job["checks"] and k not in job["results"])
            isolated_check.valid_step(value)
            require(k==job["checks"][len(job["results"])])
            job["results"][k]=value
            job["last"]="Confirmed · "+k
        elif action=="stopped":
            reason=data["reason"]
            require(isinstance(reason,str) and 0<len(reason.strip())<=300)
            job.update(state="interrupted",last="Confirmed standstill",late={"stop":reason})
        else:
            packet=data["packet"]
            report=isolated_check.verify(job,packet,node)
            require(all(report["results"].get(k)==v for k,v in job["results"].items()))
            if job["state"]=="interrupted" or job.get("cancel"):
                job.update(state="interrupted",last="Test result",late=packet)
            else:
                job["last"]="Result confirmed"
                received.append(ident)
                isolated_check.receive(r,job,node,packet)
                return {"event":ident,"cancel":False}
        received.append(ident)
        r.save("run",job["id"],job)
    return {"event":ident,"cancel":bool(job.get("cancel"))}


def decide(c,job):
    reason=c.fields["Reason"].strip()
    require(0<len(reason)<=500 and job.get("late") and job["state"]=="interrupted")
    packet=job["late"]
    require(c.fields["binding"]==digest(packet))
    job.update(reason=reason,last="Manual decision · "+c.user["name"],decision=c.op)
    if c.op=="adopt":
        require("report" in packet)
        doc,token=c.approved(job["task"])
        require(token==job["approval"])
        node=c.get("machine",job["node"])
        require(node["state"]=="active" and c.get("pair",job["node"],{}).get("state")=="connected")
        job["state"]="remote"
        isolated_check.receive(c,job,node,packet)
    else:
        require(c.op in ("retry","end"))
        if "report" in packet:
            job.update(clean=packet["report"]["clean"],results=packet["report"]["results"])
        scheduling.release(c,job)
        job["actual"]=0
        finish(c,job,"cancelled")
        if c.op=="retry":
            doc,token=c.approved(job["task"])
            require(token==job["approval"])
            enqueue(c,doc,token,job["id"])
    audit(c.db,c.user["name"],"recovery."+c.op,job["id"]+" · "+reason)


def panel(c):
    scheduling.expire(c,int(time.time()))
    if c.op:
        c.access()
        job=c.get("run",c.ref)
        require(job and job.get("node"))
        if c.op=="cancel":
            require(job["state"]=="remote")
            job["cancel"]=True
            job["last"]="Request for a cancellation"
            c.save("run",c.ref,job)
        else:
            decide(c,job)
    for job in c.all("run"):
        if not job.get("node"):
            continue
        buttons=[]
        ident=job["id"]
        late=job.get("late")
        if c.operator and job["state"]=="remote" and not job.get("cancel"):
            buttons.append(button("Request for a termination","cancel",ident))
        if c.operator and job["state"]=="interrupted" and late:
            for key,label in (("adopt","Accepting the result"),("end","Confirming the termination"),("retry","New runs row")):
                if key=="adopt" and "report" not in late:
                    continue
                buttons.append(dict(button(label,key,ident,{"Reason":""}),fixed={"binding":digest(late)}))
        yield card(ident,job["node"],STATES[job["state"]],job.get("last","No confirmation of step"),
                   job.get("reason"),"Detection of first stop on the computer when unclear."
                   if job["state"]=="interrupted" and not late else None,
                   late.get("stop") if late else None,
                   json.dumps(late["report"]["results"]) if late and "report" in late else None,
                   actions=buttons)
