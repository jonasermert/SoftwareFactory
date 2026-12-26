"""Versioned board handoff. Issue text is inert data, never a command."""
import argparse
from contextlib import closing
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3

from scripts import task_dependencies
from scripts.order_plan import simulate
from scripts.access import Denied, audit
from scripts.desktop_checkouts import git, identify
from scripts.github_api import Problem
from scripts.policy import ROOT
from scripts.projects import registry

SCHEMA = "softwarefactory.order.v1"
LABELS = {"issue": "Quell-Issue", "goal": "Target", "scope": "Scope",
          "criteria": "Acceptance criteria", "limits": "Boundaries", "tests": "Required tests"}
FIELDS = {"schema", "taskId", "taskRevision", "project", "repository", "title", "commit", *LABELS}
ACTIONS = ("orderPreview", "orderExport", "orderRead")


def schema(db):
    db.execute("""CREATE TABLE IF NOT EXISTS work_orders(
        task INTEGER NOT NULL REFERENCES tasks(id), version INTEGER NOT NULL,
        document TEXT NOT NULL, PRIMARY KEY(task,version))""")
    db.execute("""CREATE TABLE IF NOT EXISTS order_decisions(
        task INTEGER NOT NULL, version INTEGER NOT NULL, stage TEXT NOT NULL,
        sha TEXT NOT NULL, head TEXT NOT NULL, actor TEXT NOT NULL,
        verdict TEXT NOT NULL, reason TEXT NOT NULL, evidence TEXT NOT NULL,
        created TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY(task,version,stage),
        FOREIGN KEY(task,version) REFERENCES work_orders(task,version))""")


def require(ok):
    if not ok:
        raise ValueError("Invalid factory order")


def canonical(data):
    return json.dumps(data, sort_keys=True, ensure_ascii=False, separators=(",", ":"))


def digest(data):
    return hashlib.sha256(canonical(data).encode()).hexdigest()


def simulation(doc, profile):
    # The desktop catalog enriches local profiles with GitHub metadata.
    routing = {k: v for k, v in profile.items() if k not in {"id", "available", "archived", "private"}}
    if routing.get("directory") == ".":
        routing.pop("directory")
    return simulate(doc, routing, digest(routing))


def problems(fields):
    require(type(fields) is dict and set(fields) == set(LABELS))
    result = []
    for key, label in LABELS.items():
        value = fields[key]
        require(isinstance(value, str))
        if key == "issue":
            if not re.fullmatch("[1-9][0-9]{0,9}", value):
                result.append("Quell-Issue · positive number required")
        elif not value.strip() or len(value) > 6000 or "\x00" in value:
            result.append(label + " · 1 until 6000 Sign required")
    return result


def verify(doc, projects=None):
    require(type(doc) is dict and set(doc) == FIELDS | {"version", "sha256"})
    require(doc["schema"] == SCHEMA and all(type(doc[k]) is int and doc[k] > 0
            for k in ("version", "taskId", "taskRevision")))
    require(isinstance(doc["title"], str) and 0 < len(doc["title"].strip()) <= 140)
    require(re.fullmatch("[a-z0-9][a-z0-9-]*", doc["project"]))
    require(re.fullmatch("[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[a-zA-Z0-9][a-zA-Z0-9._-]*", doc["repository"]))
    require(re.fullmatch("[0-9a-f]{40}", doc["commit"]))
    require(not problems({k: doc[k] for k in LABELS}))
    require(doc["sha256"] == digest({k: v for k, v in doc.items() if k != "sha256"}))
    if projects is not None:
        p = projects.get(doc["project"])
        require(p and p.get("available", True) and p["repository"] == doc["repository"])
    return doc


def validate_backup(db):
    last = {}
    for task, version, raw in db.execute("SELECT task,version,document FROM work_orders ORDER BY task,version"):
        doc = verify(json.loads(raw))
        row = db.execute("SELECT project FROM tasks WHERE id=?", (task,)).fetchone()
        require(row and row[0] == doc["project"] and task == doc["taskId"])
        require(version == doc["version"] == last.get(task, 0) + 1)
        last[task] = version


def attach(db, tasks):
    for row in tasks.values():
        row.pop("order", None)
    for task, version, raw in db.execute("""SELECT w.task,w.version,w.document FROM work_orders w
            JOIN (SELECT task,MAX(version) v FROM work_orders GROUP BY task) t
            ON t.task=w.task AND t.v=w.version"""):
        doc = json.loads(raw)
        tasks[task]["order"] = dict(version=version, sha256=doc["sha256"], taskRevision=doc["taskRevision"])


def checkout(host, key, profile):
    try:
        path = host.links.links().get(key)
        if not path and host.desktop:
            # The operator CLI also registers non-Flutter projects in this profile.
            links = host.store.state / "projects.json"
            if links.is_file() and not links.is_symlink():
                configured = json.loads(links.read_text(encoding="utf-8"))
                if isinstance(configured, dict):
                    path = configured.get(key)
        if not isinstance(path, str) or not path or not profile.get("available", True):
            return None
        root = Path(path)
        if not root.is_absolute() or not (root / ".git").exists():
            return None
        if profile["type"].startswith("flutter-"):
            if identify(root, host.store.projects)[0] != key:
                return None
        else:
            if Path(git(root, "rev-parse", "--show-toplevel")).resolve() != root.resolve():
                return None
            repo = re.escape(profile["repository"])
            if not re.fullmatch(r"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)" +
                                repo + r"(?:\.git)?", git(root, "remote", "get-url", "--all", "origin"), re.I):
                return None
            directory = (root / profile.get("directory", ".")).resolve()
            if not directory.is_relative_to(root.resolve()) or not directory.is_dir():
                return None
            if profile["type"].startswith("dart-") and not (directory / "pubspec.yaml").is_file():
                return None
        sha = git(root, "rev-parse", "--verify", "HEAD^{commit}")
        return sha if re.fullmatch("[0-9a-f]{40}", sha) else None
    except (OSError, ValueError, Problem, RuntimeError):
        return None


def version_at(db, task, number=None):
    sql = "SELECT document FROM work_orders WHERE task=?"
    row = (db.execute(sql + " ORDER BY version DESC LIMIT 1", (task,)) if number is None
           else db.execute(sql + " AND version=?", (task, number))).fetchone()
    return verify(json.loads(row[0])) if row else None


def diff(before, after):
    if not before:
        return []
    labels = {**LABELS, "title": "Title of the Card", "taskRevision": "Card revision",
              "commit": "Commit", "repository": "Repository"}
    return [dict(label=label, before=str(before[k]), after=str(after[k]))
            for k, label in labels.items() if before[k] != after[k]]


def handle(store, user, data, identity):
    key, task, action = data.get("project"), data.get("task"), data["action"]
    require(isinstance(key, str) and type(task) is int and task > 0)
    require(set(data) <= {"action", "project", "task", "revision", "version", "fields", "preview"})
    profile = store.projects.get(key)
    if not profile or not profile.get("available", True):
        raise Denied()
    if user["role"] != "admin" and key not in user["projects"]:
        raise Denied()
    if user["role"] == "viewer" and action != "orderRead":
        raise Denied()
    sha = None if action == "orderRead" else checkout(store.overview, key, profile)
    with store.access.transaction() as db:
        actor = identity(db)
        if (actor["sid"] != user["sid"] or actor["role"] != "admin" and key not in actor["projects"]
                or actor["role"] == "viewer" and action != "orderRead"):
            raise Denied()
        row = db.execute("SELECT * FROM tasks WHERE id=? AND project=?", (task,key)).fetchone()
        if not row:
            raise Denied()
        if action == "orderRead":
            version = data.get("version")
            require(type(version) is int and version > 0)
            doc = version_at(db,task,version)
            require(doc)
            verify(doc, store.projects)
            return dict(document=doc, changes=diff(version_at(db,task,version-1),doc),
                        **simulation(doc, profile))
        if type(data.get("revision")) is not int or data["revision"] != row["revision"]:
            return {"error": "Card modified. Update board and reopen draft."}
        meta = json.loads(row["details"])
        linked = db.execute("SELECT number FROM issue_links WHERE task=?", (task,)).fetchone()
        last = version_at(db,task)
        fields = data.get("fields")
        if fields is None:
            fields = ({k:last[k] for k in LABELS} if last else dict(
                issue=str(linked[0]) if linked else "", goal=row["title"], scope=meta.get("description",""),
                criteria="\n".join(i["title"] for i in meta.get("checklist",[])),
                limits=profile.get("scope",""), tests=""))
        errors = problems(fields)
        if linked and fields["issue"] != str(linked[0]):
            errors.append("Source issue does not match the card.")
        if meta.get("archived"):
            errors.append("Recover Archived Card First.")
        blocked = task_dependencies.read_graph(db,key)[task]["blockers"]
        if blocked:
            errors.append("Blocked by " + ", ".join(f"#{n}" for n in blocked))
        if not sha:
            errors.append("Checkout missing or Git target invalid.")
        doc = dict(schema=SCHEMA, taskId=task, taskRevision=row["revision"], title=row["title"],
                   project=key, repository=profile["repository"], commit=sha, **fields)
        changes = diff(last,doc)
        doc["version"] = (last["version"] + bool(changes)) if last else 1
        doc["sha256"] = digest(doc)
        result = dict(document=doc, linked=bool(linked), errors=errors, changes=changes)
        if action == "orderPreview":
            return result
        if errors or data.get("preview") != doc["sha256"] or data.get("fields") is None:
            return {"error":"Preview no longer valid. Re-check input and checkout."}
        verify(doc,store.projects)
        if not last or changes:
            db.execute("INSERT INTO work_orders(task,version,document) VALUES(?,?,?)",
                       (task,doc["version"],canonical(doc)))
            db.execute("INSERT INTO task_events(task,kind,message) VALUES (?,?,?)",
                       (task,"order",f"Factory contract v{doc['version']} · {doc['sha256']}"))
            audit(db,actor["name"],"task.order",f"{task}/v{doc['version']}")
        return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["read", "plan"])
    parser.add_argument("file", type=Path)
    parser.add_argument("--board", action="store_true")
    args = parser.parse_args()
    try:
        with args.file.open("rb") as stream:
            raw = stream.read(524289)
        require(len(raw) <= 524288)
        projects = registry()
        doc = verify(json.loads(raw.decode("utf-8")), projects)
        if args.board:
            path = Path(os.getenv("FACTORY_STATE", ROOT / ".factory")) / "board.sqlite3"
            with closing(sqlite3.connect(path.resolve().as_uri()+"?mode=ro", uri=True)) as db:
                require(version_at(db,doc["taskId"],doc["version"]) == doc)
        result = doc
        if args.action == "plan":
            profile = projects[doc["project"]]
            result = simulation(doc, profile)
        print(json.dumps(result, ensure_ascii=True, indent=2))
    except (ValueError,TypeError,OSError,sqlite3.Error,OverflowError,RecursionError):
        parser.error("Order void or project, checksum or board version do not match.")


if __name__ == "__main__":
    main()
