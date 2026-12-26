"""Board snapshots and transactional imports for the shared board database."""
from contextlib import closing
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
import tempfile

from scripts import approvals, board_views, issue_links, milestones, task_dependencies, work_orders
from scripts.access import Denied, ROLES, audit
from scripts.pilot import tables
from scripts.tasks import DEFAULT, STATES, validate, text

# Fixed data columns only. Never install SQL, indexes, views or triggers from a backup.
COLUMNS = {
    "accounts": "name,display,role,projects,enabled,salt,verifier",
    "board_views": "id,owner,name,filters,revision,startup",
    "tasks": "id,project,title,state,revision,details",
    "milestones": "id,project,goal,start,end,revision,closed",
    "milestone_tasks": "task,milestone",
    "work_orders": "task,version,document",
    "order_decisions": "task,version,stage,sha,head,actor,verdict,reason,evidence,created",
    "issue_links": "task,repository_id,number,repository,fetched",
    "task_events": "id,task,kind,message,created",
    "audit": "id,created,actor,action,target",
    "pilot_state": "id,payload",
    "pilot_decisions": "id,binding,verdict,actor,reason,stamp",
}
OPTIONAL = {"order_decisions", "work_orders", "board_views", "milestones", "milestone_tasks", "issue_links", "pilot_state", "pilot_decisions"}
BACKUP = re.compile(r"(daily|manual|before-restore)-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}\.sqlite3")


def readonly(path):
    db = sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True, timeout=5)
    db.execute("PRAGMA trusted_schema=OFF")
    db.execute("BEGIN")
    return db


def check_db(db):
    if db.execute("PRAGMA quick_check").fetchone() != ("ok",):
        raise ValueError("integrity")
    if db.execute("PRAGMA foreign_key_check").fetchone():
        raise ValueError("references")


def checksum(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def expected(path):
    manifest = path.with_suffix(".sha256")
    if manifest.is_symlink():
        raise ValueError("manifest")
    try:
        with manifest.open("rb") as stream:
            return stream.read(65).decode("ascii")
    except FileNotFoundError:
        return None  # Windows backups have no sidecar.


def backup_folder(state):
    folder = state / "backups"
    if folder.is_symlink():
        raise ValueError("folder")
    return folder


def snapshot(source, kind):
    folder = backup_folder(source.parent)
    folder.mkdir(mode=0o700, exist_ok=True)
    name = f"{kind}-{datetime.now():%Y%m%d-%H%M%S}-{secrets.token_hex(4)}.sqlite3"
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        stage = Path(temp) / name
        with closing(readonly(source)) as src, closing(sqlite3.connect(stage)) as dest:
            src.backup(dest)
            dest.execute("PRAGMA trusted_schema=OFF")
            dest.execute("PRAGMA journal_mode=DELETE")
            if dest.execute("SELECT 1 FROM sqlite_master WHERE name='sessions'").fetchone():
                dest.execute("DELETE FROM sessions")
                if dest.execute("SELECT 1 FROM sqlite_master WHERE name='operations'").fetchone():
                    dest.execute("DELETE FROM operations WHERE kind='pair'")
                dest.commit()
            check_db(dest)
        if kind != "migration":
            manifest = stage.with_suffix(".sha256")
            manifest.write_text(checksum(stage), encoding="ascii")
            published = folder / manifest.name
            os.replace(manifest, published)
        try:
            os.replace(stage, folder / name)
        except OSError:
            if kind != "migration":
                published.unlink(missing_ok=True)
            raise
    return name


def before_migration(folder):
    source = folder / "board.sqlite3"
    if not source.is_file() or source.stat().st_size == 0:
        return
    with closing(readonly(source)) as db:
        version = db.execute("PRAGMA user_version").fetchone()[0]
        if version not in (0, 1):
            raise ValueError("Unknown board version")
        existing = {name for name, in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        if existing and not existing.intersection({"tasks", "accounts", "pilot_state"}):
            raise ValueError("Foreign database in profile")
        if version == 1 and not {"tasks", "task_events"} <= existing:
            raise ValueError("Incomplete Board Database")
        if version == 0:
            check_db(db)
            snapshot(source, "migration")


def files(folder):
    return sorted((p for p in backup_folder(folder).glob("*.sqlite3")
                   if BACKUP.fullmatch(p.name) and not p.is_symlink() and p.is_file()),
                  key=lambda p: p.stat().st_mtime_ns, reverse=True)


def daily(store):
    today = datetime.now().strftime("%Y%m%d")
    if getattr(store, "_backup_day", None) == today:
        return
    try:
        if not any(p.name.startswith(f"daily-{today}-") for p in files(store.state)):
            snapshot(store.db, "daily")
        automatic = [p for p in files(store.state) if p.name.startswith("daily-")]
        budget = os.environ.get("FACTORY_DAILY_BUDGET_BYTES")
        if budget is None:
            candidates = automatic[7:]
            shortfall = 0
        else:
            from scripts.backup_quota import plan
            policy = plan(store.state, int(budget))
            if not policy["keep"]:
                raise ValueError("No confirmed relapse copy")
            candidates = [p for p in automatic if p.name in policy["candidates"]]
            shortfall = policy["shortfall"]
        for old in candidates:
            old.unlink(missing_ok=True)
            old.with_suffix(".sha256").unlink(missing_ok=True)
        store._backup_day = today
        store.backup_warning = bool(shortfall)
    except (OSError, sqlite3.Error, ValueError):
        store.backup_warning = True


def validate_source(source, agents):
    check_db(source)
    if source.execute("PRAGMA user_version").fetchone()[0] != 1:
        raise ValueError("version")
    schema = source.execute("SELECT type,name,sql FROM sqlite_master").fetchall()
    if any(t in ("trigger", "view") or (sql or "").upper().startswith("CREATE VIRTUAL") for t, _, sql in schema):
        raise ValueError("schema")
    names = {name for t, name, _ in schema if t == "table"}
    if not (COLUMNS.keys() - OPTIONAL) <= names:
        raise ValueError("schema")
    for name in COLUMNS.keys() & names:
        actual = [row[1] for row in source.execute(f"PRAGMA table_info({name})")]
        if actual != COLUMNS[name].split(","):
            raise ValueError("columns")
    admins = []
    for name, display, role, projects, enabled, salt, verifier in source.execute("SELECT * FROM accounts"):
        keys = json.loads(projects)
        if (role not in ROLES or enabled not in (0, 1) or not isinstance(display, str)
                or not re.fullmatch(r"[a-z][a-z0-9._-]{2,39}", name)
                or not isinstance(keys, list) or not all(isinstance(k, str) for k in keys)
                or not isinstance(salt, bytes) or len(salt) != 16
                or not isinstance(verifier, bytes) or len(verifier) != 64):
            raise ValueError("account")
        if enabled and role == "admin":
            admins.append(name)
    if not admins:
        raise ValueError("no-admin")
    for project, title, state, revision, details in source.execute(
            "SELECT project,title,state,revision,details FROM tasks"):
        if (state not in STATES or not isinstance(title, str) or not title.strip()
                or not isinstance(revision, int) or revision < 1
                or not re.fullmatch(r"[a-z0-9][a-z0-9-]*", project)):
            raise ValueError("task")
        validate({**DEFAULT, **json.loads(details)}, agents)
    if source.execute("SELECT 1 FROM task_events e LEFT JOIN tasks t ON e.task=t.id WHERE t.id IS NULL").fetchone():
        raise ValueError("orphan event")
    for message, in source.execute("SELECT message FROM task_events WHERE kind='comment'"):
        text(message, 2000, True)
    if "board_views" in names:
        board_views.validate_backup(source)
    if "work_orders" in names:
        work_orders.validate_backup(source)
    if "order_decisions" in names:
        if "work_orders" not in names:
            raise ValueError("orders missing")
        approvals.validate_backup(source)
    if "issue_links" in names:
        for row in source.execute("SELECT repository_id,number,repository,fetched FROM issue_links"):
            issue_links.validate(*row)
        if source.execute("SELECT 1 FROM issue_links l LEFT JOIN tasks t ON l.task=t.id WHERE t.id IS NULL").fetchone():
            raise ValueError("orphan issue")
    if "pilot_state" in names:
        for payload, in source.execute("SELECT payload FROM pilot_state"):
            if not isinstance(json.loads(payload), dict):
                raise ValueError("pilot")
    if "milestones" in names or "milestone_tasks" in names:
        if not {"milestones", "milestone_tasks"} <= names:
            raise ValueError("incomplete planning data")
        milestones.read(source)
    else:
        task_dependencies.read_graph(source)
    return names, admins


def replace_rows(db, source, names):
    from scripts.ops_core import schema
    schema(db)
    if db.execute("SELECT 1 FROM operations WHERE kind='run' AND json_extract(body,'$.state') IN ('running','cancelling','remote','leased','interrupted')").fetchone():
        raise ValueError("Clear test runs before recovery")
    # Operational credentials and active leases must never be restored from a board backup.
    db.execute("DELETE FROM operations")
    tables(db)
    board_views.schema(db)
    work_orders.schema(db)
    issue_links.schema(db)
    milestones.schema(db)
    for name in ("sessions", "failures", *reversed(COLUMNS)):
        db.execute(f"DELETE FROM {name}")
    for name, columns in COLUMNS.items():
        if name in names:
            marks = ",".join("?" for _ in columns.split(","))
            db.executemany(f"INSERT INTO {name} ({columns}) VALUES ({marks})",
                           source.execute(f"SELECT {columns} FROM {name}"))
    if db.execute("PRAGMA foreign_key_check").fetchone():
        raise ValueError("references")


def restore(store, db, path, actor):
    if path.is_symlink() or not path.is_file() or path.samefile(store.db):
        raise ValueError("source")
    if BACKUP.fullmatch(path.name):
        saved = expected(path)
        if saved is not None and checksum(path) != saved:
            raise ValueError("checksum")
    with closing(readonly(path)) as source:
        names, _ = validate_source(source, store.board.agents)
        # Caller holds BEGIN IMMEDIATE. No other writer can slip in between the
        # safety snapshot and the replacement. Exceptions roll back every row.
        safety = snapshot(store.db, "before-restore")
        replace_rows(db, source, names)
        audit(db, actor, "desktop.restore", safety)
    return {"signedOut": True, "safety": safety}


def manage(store, db, user, data):
    if user["role"] != "admin":
        raise Denied()
    action = data.get("action")
    if action in ("restore", "import"):
        if data.get("confirm") is not True:
            raise ValueError("confirmation")
        if action == "restore":
            name = data["file"]
            if not BACKUP.fullmatch(name):
                raise ValueError("filename")
            path = backup_folder(store.state) / name
        else:
            path = Path(data["file"])
            if not path.is_absolute() or path.suffix.lower() not in (".sqlite3", ".db", ".sqlite"):
                raise ValueError("file")
        return restore(store, db, path, user["name"])
    if action == "backup":
        audit(db, user["name"], "desktop.backup", snapshot(store.db, "manual"))
    elif action != "status":
        raise ValueError("action")
    return {"folder": str(store.state), "schema": db.execute("PRAGMA user_version").fetchone()[0],
            "size": store.db.stat().st_size, "sqlite": sqlite3.sqlite_version,
            "tasks": db.execute("SELECT count(*) FROM tasks").fetchone()[0],
            "integrity": db.execute("PRAGMA quick_check").fetchone()[0] == "ok",
            "warning": getattr(store, "backup_warning", False),
            "backups": [{"file": p.name, "size": p.stat().st_size} for p in files(store.state)]}
