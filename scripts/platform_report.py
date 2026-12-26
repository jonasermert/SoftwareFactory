"""Strict, anonymous, per-commit platform evidence for the admin dashboard."""
from contextlib import closing
from datetime import datetime, timezone
import json
import re
import sqlite3

SCHEMA = "softwarefactory.platform.v1"
WEB = ("container", "login", "status", "board", "restart", "relogin", "statusAfter", "persisted")
WINDOWS = ("install", "login", "flutter", "backup", "restart", "relogin", "persisted", "rehearsal")
TARGETS = {"pi-arm64": WEB, "web-amd64": WEB, "windows-amd64": WINDOWS}
LABELS = {
    "pi-arm64": "Raspberry Pi · ARM64", "web-amd64": "Web · AMD64", "windows-amd64": "Windows · AMD64",
    "hardware": "Hardware", "vm": "Virtual machine", "emulated": "Emulation",
    "container": "Container start", "login": "Sign-in", "status": "Status and web files",
    "board": "Test card", "restart": "Restart", "relogin": "Re-registration",
    "statusAfter": "Status after restart", "persisted": "Stored data",
    "install": "Installation", "flutter": "Local Flutter test", "backup": "Backup",
    "rehearsal": "Restoration sample",
}
MODES = ("hardware", "vm", "emulated")


def require(ok):
    if not ok:
        raise ValueError("Invalid platform evidence")


def validate(row):
    require(type(row) is dict and set(row) == {
        "schema", "target", "mode", "commit", "createdAt", "version", "runtime", "checks"})
    require(row["schema"] == SCHEMA and row["target"] in TARGETS and row["mode"] in MODES)
    require(re.fullmatch("[0-9a-f]{40}", row["commit"]))
    require(re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", row["createdAt"]))
    require(datetime.fromisoformat(row["createdAt"].replace("Z", "+00:00")) <= datetime.now(timezone.utc))
    for key in ("version", "runtime"):
        require(re.fullmatch(r"[0-9]{1,6}(?:\.[0-9]{1,6}){1,4}(?:-rc\.[0-9]{1,6})?", row[key]))
    checks = row["checks"]
    require(type(checks) is dict and set(checks) == set(TARGETS[row["target"]]))
    stopped = False
    for name in TARGETS[row["target"]]:
        step = checks[name]
        require(type(step) is dict and set(step) == {"status", "ms"})
        require(type(step["ms"]) is int and 0 <= step["ms"] <= 86400000)
        if stopped:
            require(step == {"status": "skipped", "ms": 0})
        else:
            require(step["status"] in ("passed", "failed"))
            stopped = step["status"] == "failed"
    return row


def overview(state, current, incoming=None):
    path = state / "platform-acceptance.sqlite3"
    require(not path.is_symlink())
    if incoming is not None:
        validate(incoming)
    rows = []
    if path.exists() or incoming is not None:
        with closing(sqlite3.connect(path)) as db, db:
            db.execute("CREATE TABLE IF NOT EXISTS evidence (body TEXT PRIMARY KEY, stamp TEXT NOT NULL)")
            if incoming is not None:
                db.execute("INSERT OR IGNORE INTO evidence VALUES (?,?)",
                           (json.dumps(incoming, sort_keys=True), incoming["createdAt"]))
            seen = set()
            for body, in db.execute("SELECT body FROM evidence ORDER BY stamp DESC, rowid DESC"):
                row = validate(json.loads(body))
                key = (row["commit"], row["target"], row["mode"])
                if key in seen:
                    continue
                seen.add(key)
                passed = all(step["status"] == "passed" for step in row["checks"].values())
                native = row["mode"] == "hardware" or (
                    row["mode"] == "vm" and row["target"] != "pi-arm64")
                ordered = {key: row["checks"][key] for key in TARGETS[row["target"]]}
                rows.append(dict(row, checks=ordered, current=current == row["commit"], passed=passed,
                                 accepted=passed and native and current == row["commit"]))
    return dict(labels=LABELS, results=rows, pending=[target for target in TARGETS
                if not any(r["accepted"] and r["target"] == target for r in rows)])
