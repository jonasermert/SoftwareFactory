"""Local, revision-bound decisions. No GitHub writes or workflow triggers."""
from scripts import task_dependencies, work_orders as orders
from scripts.access import Denied, audit


def author(db, task, version):
    # Phase 49 already records the exporting account, including on old boards.
    row = db.execute("SELECT id,actor FROM audit WHERE action='task.order' AND target=? ORDER BY id LIMIT 1",
                     (f"{task}/v{version}",)).fetchone()
    if not row:
        return None
    event, name = row
    for old, new in db.execute("SELECT actor,target FROM audit WHERE action='rename-admin' AND id>? ORDER BY id",
                               (event,)):
        if name == old:
            name = new
    return name


def validate(stage, verdict, reason, evidence):
    orders.require(stage in ("spec", "review") and verdict in ("approve", "revise", "stop"))
    orders.require(isinstance(reason, str) and reason.strip() and len(reason) <= 500)
    orders.require(isinstance(evidence, str) and len(evidence) <= 1000)
    if stage == "review" and verdict == "approve":
        orders.require(evidence.strip())


def validate_backup(db):
    approved = set()
    seen = set()
    for task, version, stage, sha, head, actor, verdict, reason, evidence, stamp in db.execute(
            "SELECT * FROM order_decisions ORDER BY task,version,stage='review'"):
        doc = orders.version_at(db, task, version)
        validate(stage, verdict, reason, evidence)
        orders.require(doc and doc["sha256"] == sha and doc["commit"] == head)
        orders.require(isinstance(actor, str) and actor and isinstance(stamp, str))
        orders.require((task, version, stage) not in seen)
        seen.add((task, version, stage))
        if stage == "review":
            orders.require((task, version) in approved)
        elif verdict == "approve":
            approved.add((task, version))


def entry(db, user, task, head, graph):
    doc = orders.version_at(db, task)
    version = doc["version"]
    owner = author(db, task, version)
    revision = db.execute("SELECT revision FROM tasks WHERE id=?", (task,)).fetchone()[0]
    history = [dict(row) for row in db.execute(
        "SELECT * FROM order_decisions WHERE task=? ORDER BY version DESC,stage='spec'", (task,))]
    current = [d for d in history if d["version"] == version and d["sha"] == doc["sha256"]
               and d["head"] == doc["commit"]]
    last = current[0] if current else None
    stage = "review" if last and (last["stage"] == "review" or last["verdict"] == "approve") else "spec"
    status = last["verdict"] if last and last["stage"] == stage else "pending"
    from scripts.extensions import checks
    from scripts.ops_core import schema
    schema(db)
    blocked = checks(db, doc)
    if not head:
        blocked.append("Check checkout or git target.")
    elif head != doc["commit"]:
        blocked.append("Commit modified. Export new version.")
    if revision != doc["taskRevision"] or graph[task]["archived"]:
        blocked.append("Card modified or archived. Check the version.")
    if graph[task]["blockers"]:
        blocked.append("Complete open predecessors.")
    if not owner:
        blocked.append("Author not detectable.")
    if blocked:
        status = "stale"
    pending = []
    if status == "pending":
        if stage == "spec":
            pending.append("Independent verification of the specification")
        pending.append("Testing for this commit · " + doc["tests"])
    allowed = status == "pending" and user["role"] in ("admin", "operator") and owner != user["name"]
    from scripts.ops_core import Records
    threads = [t for t in Records(db,doc["project"]).all("thread")
               if t["order"]==doc["sha256"] and t["head"]==doc["commit"]]
    pending.extend("Note · "+t["id"][:10] for t in threads if not t["required"] and not t["done"])
    token = orders.digest([doc["sha256"], stage, current, owner, revision, head] + ([threads] if threads else []))
    return dict(document=doc, threadIds=[t["id"] for t in threads], author=owner, stage=stage, status=status, blocked=blocked,
                pending=pending, history=history, canDecide=allowed, token=token,
                changes=orders.diff(orders.version_at(db, task, version-1), doc))


def handle(store, user, data, identity):
    deciding = data["action"] == "decide"
    if deciding:
        orders.require(set(data) == {"action", "project", "task", "stage", "token", "verdict", "reason", "evidence"})
        orders.require(type(data["task"]) is int and isinstance(data["project"], str))
        if user["role"] not in ("admin", "operator"):
            raise Denied()
        validate(data["stage"], data["verdict"], data["reason"], data["evidence"])
    else:
        orders.require(set(data) == {"action"})
    # Resolve each authorized checkout once, outside the board write lock.
    with store.access.transaction() as db:
        keys = {key for key, in db.execute("SELECT DISTINCT project FROM tasks JOIN work_orders ON tasks.id=work_orders.task")
                if key in store.projects and (user["role"] == "admin" or key in user["projects"])
                and (not deciding or key == data["project"])}
    heads = {key: orders.checkout(store.overview, key, store.projects[key]) for key in keys}
    with store.access.transaction() as db:
        actor = identity(db)
        if actor["sid"] != user["sid"]:
            raise Denied()
        graph = task_dependencies.read_graph(db)
        result = []
        for task, key in db.execute("SELECT DISTINCT t.id,t.project FROM tasks t JOIN work_orders w ON t.id=w.task ORDER BY t.id DESC"):
            if key not in heads or (actor["role"] != "admin" and key not in actor["projects"]):
                continue
            if deciding and task != data["task"]:
                continue
            item = entry(db, actor, task, heads[key], graph)
            if item["document"]["repository"] != store.projects[key]["repository"]:
                raise Denied()
            if not deciding:
                from scripts.pr_quality import Records, reports
                item["quality"] = [q for q in reports(Records(db,key),item["document"]["repository"],heads[key])
                                   if q["head"] == item["document"]["commit"]]
                result.append(item)
                continue
            if item["token"] != data["token"] or item["stage"] != data["stage"] or item["status"] != "pending":
                raise Denied(409, "stale")
            if not item["canDecide"]:
                raise Denied()
            doc = item["document"]
            stage, verdict = item["stage"], data["verdict"]
            db.execute("""INSERT INTO order_decisions(task,version,stage,sha,head,actor,verdict,reason,evidence)
                       VALUES(?,?,?,?,?,?,?,?,?)""",
                       (task, doc["version"], stage, doc["sha256"], doc["commit"], actor["name"],
                        verdict, data["reason"].strip(), data["evidence"].strip()))
            if item["threadIds"]:
                from scripts.ops_core import Records as ThreadRecords
                ThreadRecords(db,key).save("threadDecision",item["token"],
                    dict(stage=stage,head=doc["commit"],order=doc["sha256"],verdict=verdict,threads=item["threadIds"]))
            audit(db, actor["name"], f"order.{stage}.{verdict}",
                  f"{key}/{task}/v{doc['version']}@{doc['commit']}#{doc['sha256']}")
            return {"saved": True}
        if deciding:
            raise Denied()
        return {"items": result}
