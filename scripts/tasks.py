"""Local board shared by the dashboard and CLI. All writes are transactional."""
from contextlib import closing
from datetime import date
import json
import sqlite3

from scripts import issue_links, milestones, task_dependencies, work_orders

PRIORITIES = ("low", "normal", "high", "critical")
STATES = ("todo", "doing", "done")
DEFAULT = {"dependsOn": [], "priority": "normal", "due": "", "description": "", "category": "",
           "labels": [], "agent": "", "checklist": [], "archived": False, "parent": None}


class Conflict(Exception):
    """The client edited an older revision."""


def text(value, limit, required=False):
    if not isinstance(value, str) or len(value) > limit or (required and not value.strip()):
        raise ValueError(f"Enter up to {limit} characters")
    value.encode("utf-8")
    return value.strip()


def validate(fields, agents):
    task_dependencies.validate_ids(fields.get("dependsOn", []))
    if fields["priority"] not in PRIORITIES or type(fields["archived"]) is not bool:
        raise ValueError("Invalid priority or archiving")
    if fields["parent"] is not None and type(fields["parent"]) is not int:
        raise ValueError("Invalid parent task")
    if fields["due"] != "" and date.fromisoformat(text(fields["due"], 10)).isoformat() != fields["due"]:
        raise ValueError("Date required in YYYY-MM-DD format")
    if text(fields["agent"], 80) and fields["agent"] not in agents:
        raise ValueError("Unknown worker")
    fields["description"] = text(fields["description"], 6000)
    fields["category"] = text(fields["category"], 50)
    labels = fields["labels"]
    if not isinstance(labels, list) or len(labels) > 12:
        raise ValueError("Maximal 12 Labels")
    fields["labels"] = list(dict.fromkeys(text(s, 32, True) for s in labels))
    items = fields["checklist"]
    if not isinstance(items, list) or len(items) > 40:
        raise ValueError("Maximal 40 Test points")
    for item in items:
        if not isinstance(item, dict) or set(item) != {"title", "done"} or type(item["done"]) is not bool:
            raise ValueError("Invalid test point")
        item["title"] = text(item["title"], 140, True)


class TaskBoard:
    def __init__(self, path, projects, agents):
        self.unavailable = set()
        self.path, self.projects, self.agents = path, projects, agents
        with closing(sqlite3.connect(path)) as db, db:
            db.execute("BEGIN IMMEDIATE")
            version = db.execute("PRAGMA user_version").fetchone()[0]
            if version > 1:
                raise ValueError("Newer board version recognized")
            if version == 0:
                db.execute("""CREATE TABLE IF NOT EXISTS tasks(
                    id INTEGER PRIMARY KEY, project TEXT NOT NULL, title TEXT NOT NULL,
                    state TEXT DEFAULT 'todo' CHECK(state IN ('todo','doing','done')))""")
                db.execute("ALTER TABLE tasks ADD COLUMN revision INTEGER NOT NULL DEFAULT 1")
                db.execute("ALTER TABLE tasks ADD COLUMN details TEXT NOT NULL DEFAULT '{}'")
                db.execute("""CREATE TABLE task_events(
                    id INTEGER PRIMARY KEY, task INTEGER NOT NULL REFERENCES tasks(id),
                    kind TEXT NOT NULL, message TEXT NOT NULL,
                    created TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')))""")
                db.execute("CREATE INDEX events_by_task ON task_events(task,id)")
                db.execute("INSERT INTO task_events(task,kind,message) SELECT id,'migrated','Card imported' FROM tasks")
                db.execute("PRAGMA user_version = 1")

            issue_links.schema(db)
            milestones.schema(db)
            work_orders.schema(db)

    def list(self):
        return self.snapshot()["tasks"]

    def snapshot(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.row_factory = sqlite3.Row
            db.execute("BEGIN")
            tasks = {}
            for row in db.execute("SELECT * FROM tasks ORDER BY id DESC"):
                data = dict(row)
                tasks[row["id"]] = {**DEFAULT, **json.loads(data.pop("details")), **data, "events": []}
                tasks[row["id"]].pop("issue", None)
            task_dependencies.resolve(tasks)
            work_orders.attach(db, tasks)
            issue_links.attach(db, tasks, self.unavailable)
            for event in db.execute("SELECT * FROM task_events ORDER BY id DESC"):
                tasks[event["task"]]["events"].append(dict(event))
            plans = milestones.overview(db, tasks)
            return {"tasks": list(tasks.values()), "milestones": list(plans.values())}

    def change(self, data, authorize=None, record=None, *, issue=None):
        if not isinstance(data, dict):
            raise ValueError("Missing task")
        with closing(sqlite3.connect(self.path)) as db, db:
            db.row_factory = sqlite3.Row
            db.execute("BEGIN IMMEDIATE")
            if data.get("action") in ("saveMilestone", "closeMilestone"):
                try:
                    return milestones.change(db, data, self.projects, authorize, record)
                except milestones.PlanConflict:
                    raise Conflict() from None
            if "id" not in data:
                key = data.get("project")
                if not isinstance(key, str) or key not in self.projects or set(data) - DEFAULT.keys() - {"project", "title"}:
                    raise ValueError("Invalid project or field")
                if authorize:
                    authorize(db, key)
                if issue:
                    issue_links.validate(*issue)
                    linked = issue_links.existing(db, key, *issue[:2])
                    if linked:
                        db.execute("UPDATE issue_links SET repository=?, fetched=? WHERE task=?",
                                   (*issue[2:], linked))
                        return linked
                title = text(data.get("title"), 140, True)
                details = {**DEFAULT, **{k: data[k] for k in DEFAULT if k in data}}
                validate(details, self.agents)
                if details["parent"] is not None:
                    parent = db.execute("SELECT * FROM tasks WHERE id=?", (details["parent"],)).fetchone()
                    if not parent or parent["project"] != key:
                        raise ValueError("Parent card must be in the same project")
                    meta = json.loads(parent["details"])
                    if meta.get("archived") or meta.get("parent") is not None:
                        raise ValueError("Only active main cards may have subtasks")
                task = db.execute("INSERT INTO tasks(project,title,details) VALUES(?,?,?)",
                                  (key, title, json.dumps(details))).lastrowid
                if details["dependsOn"]:
                    task_dependencies.check_write(db, key, task, [], False)
                kind, note = "created", "Task created"
                if issue:
                    db.execute("INSERT INTO issue_links(task,repository_id,number,repository,fetched) "
                               "VALUES (?,?,?,?,?)", (task, *issue))
                    note = f"From GitHub Issue #{issue[1]} created"
            else:
                task = data["id"]
                if type(task) is not int:
                    raise ValueError("Invalid ID")
                row = db.execute("SELECT * FROM tasks WHERE id=?", (task,)).fetchone()
                if not row:
                    raise Conflict()
                if authorize:
                    authorize(db, row["project"])
                fields = {**DEFAULT, **json.loads(row["details"])}
                if set(data) == {"id", "from", "state"}:  # RC 3 clients
                    if data["from"] != row["state"]:
                        raise Conflict()
                    patch = {"state": data["state"]}
                elif (type(data.get("revision")) is int and
                      set(data) in ({"id", "revision", "patch"}, {"id", "revision", "comment"})):
                    if data["revision"] != row["revision"]:
                        raise Conflict()
                    patch = data.get("patch", {})
                    if not isinstance(patch, dict) or (not patch and "comment" not in data):
                        raise ValueError("Empty change")
                else:
                    raise ValueError("ID, revision and change required")
                if fields["archived"] and patch != {"archived": False}:
                    raise ValueError("Recover Archived Card First")
                if set(patch) - (DEFAULT.keys() - {"parent"}) - {"title", "state"}:
                    raise ValueError("Unknown field")
                title = text(patch.get("title", row["title"]), 140, True)
                state = patch.get("state", row["state"])
                if state not in STATES:
                    raise ValueError("Invalid status")
                previous = fields["dependsOn"]
                fields.update({k: v for k, v in patch.items() if k in DEFAULT})
                validate(fields, self.agents)
                kind, note = "edited", ", ".join(sorted(patch))
                if "comment" in data:
                    kind, note = "comment", text(data["comment"], 2000, True)
                elif "archived" in patch:
                    kind, note = ("archived", "Archived") if fields["archived"] else ("restored", "Restoration")
                elif state != row["state"]:
                    kind, note = "moved", f"{row['state']} → {state}"
                db.execute("UPDATE tasks SET title=?,state=?,details=?,revision=revision+1 WHERE id=?",
                           (title, state, json.dumps(fields), task))
                if previous != fields["dependsOn"] or state != row["state"] or "archived" in patch:
                    task_dependencies.check_write(db, row["project"], task, previous, state != row["state"])
                if previous != fields["dependsOn"]:
                    note += " · Conditions " + (", ".join(f"#{i}" for i in fields["dependsOn"]) or "removed")
            db.execute("INSERT INTO task_events(task,kind,message) VALUES(?,?,?)", (task, kind, note))
            if record:
                record(db, task, kind)
            return task
