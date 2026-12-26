"""Shared transaction-bound operations. Only registered, read-only checks."""
import json
from pathlib import Path
import threading
import time
from uuid import uuid4

from scripts import approvals, task_dependencies, work_orders
from scripts.access import Denied
from scripts.desktop_checkouts import git

ACTIVE = ("running", "cancelling", "interrupted", "leased", "remote")
STATES = {"waiting":"Waiting", "blocked":"Blocked", "running":"Running",
          "cancelling":"Request for a cancellation", "cancelled":"Cancelled", "failed":"Failed",
          "passed":"Passed", "interrupted":"Interrupted · Testing required",
          "leased":"Reserved", "remote":"Started remotely"}
CHECKS = ("commit", "tree", "whitespace")


def require(ok, message="Check input."):
    if not ok:
        raise Denied(400, message)


def card(title, *lines, actions=(), **other):
    return dict(title=title, lines=[str(s) for s in lines if s is not None], actions=list(actions), **other)


def button(label, op, ref="", fields=None):
    return dict(label=label, op=op, ref=ref, fields=fields or {})


def schema(db):
    db.execute("""CREATE TABLE IF NOT EXISTS operations(
      project TEXT, kind TEXT, id TEXT, body TEXT NOT NULL, PRIMARY KEY(project,kind,id))""")


class Records:
    def __init__(self, db, project):
        self.db, self.key = db, project

    def get(self, kind, ident, default=None):
        row = self.db.execute("SELECT body FROM operations WHERE project=? AND kind=? AND id=?",
                              (self.key, kind, ident)).fetchone()
        return json.loads(row[0]) if row else default

    def all(self, kind):
        return [json.loads(row[0]) for row in self.db.execute(
            "SELECT body FROM operations WHERE project=? AND kind=? ORDER BY rowid DESC", (self.key, kind))]

    def save(self, kind, ident, value):
        if kind == "run":
            from scripts.timeline import emit
            emit(self,value)
        self.db.execute("""INSERT INTO operations VALUES(?,?,?,?)
            ON CONFLICT(project,kind,id) DO UPDATE SET body=excluded.body""",
            (self.key, kind, ident, json.dumps(value, allow_nan=False)))


class Context(Records):
    def __init__(self, store, db, user, key, data):
        super().__init__(db, key)
        self.store, self.user = store, user
        self.admin = user["role"] == "admin"
        self.operator = self.admin or user["role"] == "operator"
        self.op, self.ref, self.fields = (data.get(k, v) for k,v in (("op",""),("ref",""),("fields",{})))
        require(isinstance(self.op,str) and isinstance(self.ref,str) and isinstance(self.fields,dict)
                and all(isinstance(v,str) for v in self.fields.values()))
        self.cursor = self.next_cursor = data.get("cursor",0)
        require(type(self.cursor) is int and 0 <= self.cursor < 2**63)
        self.after = []
        self.notice = ""

    def access(self, admin=False):
        if not (self.admin if admin else self.operator):
            raise Denied()

    def approved(self, task):
        row = self.db.execute("SELECT project FROM tasks WHERE id=?", (task,)).fetchone()
        require(row and row[0] == self.key)
        profile = self.store.projects[self.key]
        head = work_orders.checkout(self.store.overview, self.key, profile)
        item = approvals.entry(self.db, self.user, task, head, task_dependencies.read_graph(self.db))
        doc = item["document"]
        require(item["status"] == "approve" and item["stage"] == "review"
                and doc["repository"] == profile["repository"], "Release, Card or Commit Modified.")
        return doc, item["token"]


def enqueue(c, doc, token, parent="", checks=CHECKS, **extra):
    unique = work_orders.digest([doc["sha256"],parent])
    for job in c.all("run"):
        if job["unique"] == unique:
            return job
    job = dict(id=uuid4().hex, project=c.key, unique=unique, task=doc["taskId"], version=doc["version"],
               head=doc["commit"], approval=token, sha=doc["sha256"], state="waiting", created=time.time(),
               parent=parent, checks=list(checks), results={}, **extra)
    c.save("run",job["id"],job)
    return job


def eligible(c, job):
    doc, token = c.approved(job["task"])
    require(token == job["approval"] and doc["sha256"] == job["sha"], "Renew the authorisation.")
    require(not any(j["id"] != job["id"] and j["state"] in ACTIVE for j in c.all("run")),
            "The project is already reserved.")
    require(job["checks"] and all(k in CHECKS for k in job["checks"]))


def check(root, head, step):
    if step == "commit":
        return git(root, "rev-parse", "--verify", head+"^{commit}") == head
    if step == "tree":
        return bool(git(root, "rev-parse", "--verify", head+"^{tree}"))
    if step == "whitespace":
        git(root, "diff-tree", "--no-ext-diff", "--no-textconv", "--check", "--root", "-r", head)
        return True
    raise ValueError()


def finish(records, job, state):
    job.update(state=state, ended=time.time())
    from scripts.budgets import settle
    settle(records,job)
    records.save("run", job["id"], job)


def execute(store, key, ident, root, runner=check):
    while True:
        with store.access.transaction() as db:
            records = Records(db,key)
            job = records.get("run",ident)
            if not job or job["state"] not in ("running","cancelling"):
                return
            if job["state"] == "cancelling":
                return finish(records,job,"cancelled")
            step = next((k for k in job["checks"] if k not in job["results"]),None)
            if step is None:
                return finish(records,job,"passed")
            job["active"] = step
            job["stepStart"] = time.time()
            records.save("run",ident,job)
        try:
            ok = runner(root,job["head"],step)
        except Exception:
            ok = False
        with store.access.transaction() as db:
            records = Records(db,key)
            job = records.get("run",ident)
            if not job or job["state"] not in ("running","cancelling"):
                return
            job["results"][step] = dict(start=job["stepStart"], end=time.time(), ok=bool(ok))
            job.pop("active",None)
            records.save("run",ident,job)
            if job["state"] == "cancelling" or not ok:
                return finish(records,job,"cancelled" if job["state"]=="cancelling" else "failed")


def recover(db):
    schema(db)
    for project, ident, raw in db.execute("SELECT project,id,body FROM operations WHERE kind='run'").fetchall():
        job = json.loads(raw)
        if job["state"] in ("running","cancelling"):
            job.update(state="interrupted", reason="Process ended. Check the result manually.")
            Records(db,project).save("run",ident,job)


def start(c, job):
    try:
        eligible(c,job)
        root = c.store.overview.links.links().get(c.key)
        require(root, "Local checkout missing.")
        from scripts.runtime_profile import current
        profile = current(c)
        require(profile and job.get("expectedProfile",profile["sha256"])==profile["sha256"],"Test environment modified.")
        job["profile"]=profile
        from scripts.budgets import reserve
        reserve(c,job)
    except Denied as exc:
        job.update(state="blocked", reason=exc.reason)
    else:
        job.update(state="running", started=time.time(), reason="")
        c.after.append(threading.Thread(target=execute,args=(c.store,c.key,job["id"],Path(root)),daemon=True))
    c.save("run",job["id"],job)


def queue(c):
    if c.op:
        c.access()
        if c.op == "enqueue":
            doc,token = c.approved(int(c.ref))
            require(c.fields.get("approval")==token, "Changes in status.")
            enqueue(c,doc,token)
        else:
            job = c.get("run",c.ref)
            require(job)
            state = job["state"]
            if c.op == "start" and state in ("waiting","blocked"):
                start(c,job)
            elif c.op == "cancel" and state in ("waiting","blocked","running"):
                if state == "running":
                    job["state"]="cancelling"
                    c.save("run",job["id"],job)
                else:
                    finish(c,job,"cancelled")
            elif c.op == "close" and state == "interrupted" and not job.get("node"):
                require(c.fields.get("Reason","").strip())
                job["reason"]=c.fields["Reason"][:500]
                finish(c,job,"cancelled")
            elif c.op not in ("start","cancel"):
                raise Denied(409,"Changes in status.")
    jobs = c.all("run")
    yield card("Local Git Exams", "Commit, check file tree and void space. No build or push.")
    if c.operator:
        for task, in c.db.execute("""SELECT DISTINCT t.id FROM tasks t JOIN order_decisions d ON d.task=t.id
                    WHERE t.project=? AND d.stage='review' AND d.verdict='approve'""",(c.key,)):
            try:
                doc,token = c.approved(task)
            except Denied:
                continue
            if not any(j["sha"] == doc["sha256"] and not j["parent"] for j in jobs):
                yield card(doc["title"],doc["commit"],actions=[dict(button("Queue","enqueue",str(task)),fixed={"approval":token})])
    for job in jobs:
        s,ident=job["state"],job["id"]
        buttons=[]
        if c.operator:
            if s in ("waiting","blocked"):
                buttons.append(button("Start","start",ident))
            if s in ("waiting","blocked","running"):
                buttons.append(button("Cancel","cancel",ident))
            if s=="interrupted" and not job.get("node"):
                buttons.append(button("Close as broken","close",ident,{"Reason":""}))
        yield card(f"#{job['task']} · v{job['version']} · {STATES[s]}",ident,job["head"],
                   job.get("reason"),job.get("active")," · ".join(job["checks"]),
                   *[k+(" ✓" if v["ok"] else " ×") for k,v in job["results"].items()],actions=buttons)
