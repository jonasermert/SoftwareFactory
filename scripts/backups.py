"""Admin inventory and disposable board restore. No live restore over HTTP."""
from contextlib import closing, contextmanager
from datetime import datetime, timezone
from itertools import zip_longest
from pathlib import Path
import shutil
import sqlite3
import tempfile

from scripts.access import Access, Denied, audit
from scripts.desktop_storage import (BACKUP, COLUMNS, backup_folder, check_db, checksum, expected,
                                     files, readonly, replace_rows, snapshot, validate_source)
from scripts.github_api import Problem
from scripts.tasks import TaskBoard


def describe(path):
    try:
        stat = path.stat()
        with path.open("rb") as stream:
            header = stream.read(100)
        schema = (int.from_bytes(header[60:64], "big") if len(header) == 100
                  and header.startswith(b"SQLite format 3\0") else None)
        digest = checksum(path)
        saved = expected(path)
        return dict(file=path.name, at=datetime.fromtimestamp(stat.st_mtime, timezone.utc).isoformat(),
                    size=stat.st_size, schema=schema, sha256=digest, legacy=saved is None,
                    eligible=schema == 1 and saved in (None, digest))
    except (OSError, ValueError):
        return dict(file=path.name, eligible=False)


@contextmanager
def verified_copy(state, name, digest):
    if not isinstance(name, str) or not BACKUP.fullmatch(name):
        raise ValueError("filename")
    path = backup_folder(state) / name
    if path.is_symlink() or not path.is_file() or path.samefile(state / "board.sqlite3"):
        raise ValueError("source")
    with tempfile.TemporaryDirectory(dir=state, prefix=".rehearsal-") as temp:
        copy = Path(temp) / "source.sqlite3"
        shutil.copyfile(path, copy)
        if checksum(copy) != digest or expected(path) not in (None, digest):
            raise ValueError("checksum")
        yield copy


def rehearse(store, path):
    target = path.parent / "trial.sqlite3"
    access = Access(target, store.projects)
    TaskBoard(target, store.projects, store.board.agents)
    with closing(readonly(path)) as src:
        names, _ = validate_source(src, store.board.agents)
        with access.transaction() as dest:
            replace_rows(dest, src, names)
        with closing(readonly(target)) as dest:
            check_db(dest)
            for table in ("tasks", "task_events", "work_orders", "order_decisions", "issue_links", "board_views", "milestones", "milestone_tasks"):
                if table not in names:
                    continue
                query = f"SELECT {COLUMNS[table]} FROM {table} ORDER BY 1,2" + (",3" if table == "order_decisions" else "")
                if any(a != b for a, b in zip_longest(src.execute(query), dest.execute(query))):
                    raise ValueError("comparison")
            tasks = dest.execute("SELECT COUNT(*) FROM tasks").fetchone()[0]
            comments = dest.execute("SELECT COUNT(*) FROM task_events WHERE kind='comment'").fetchone()[0]
    return dict(tasks=tasks, comments=comments, pilot=sorted(names & {"pilot_state", "pilot_decisions"}))


def handle(store, data, user):
    if user["role"] != "admin":
        raise Denied()
    action = data["action"]
    result = {}
    try:
        if action == "probeBackup" and set(data) == {"action", "file", "sha256"}:
            with verified_copy(store.state, data["file"], data["sha256"]) as copy:
                result["report"] = dict(file=data["file"], sha256=data["sha256"], **rehearse(store, copy))
        elif data == {"action": "createBackup"}:
            with store.access.transaction() as db:
                result["created"] = snapshot(store.db, "manual")
                audit(db, user["name"], "board.backup", result["created"])
        elif data != {"action": "backups"}:
            raise ValueError("request")
        result["backups"] = [describe(path) for path in files(store.state)]
        return result
    except (OSError, sqlite3.Error, TypeError, ValueError, RecursionError, OverflowError):
        raise Problem("backup-invalid" if action == "probeBackup" else "backup-unavailable") from None
