"""One reviewed Dart line at a time. Never accept a path or replacement from the client."""
from contextlib import closing
from difflib import SequenceMatcher, unified_diff
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import sqlite3
import tempfile
from uuid import uuid4

from scripts.desktop_checkouts import git, inspect
from scripts.desktop_checks import flutter
from scripts.diagnostics import diagnosis, source
from scripts.github_api import Problem

LIMIT = 256 * 1024
ACTIONS = ("repairPreview", "repairApply", "repairUndo")


def digest(raw):
    return sha256(raw).hexdigest()


def read(path):
    stat = path.stat()
    if stat.st_size > LIMIT or stat.st_nlink != 1:
        raise Problem("unsupported")
    raw = path.read_bytes()
    try:
        lines = raw.decode("utf-8").splitlines(keepends=True)
    except UnicodeError:
        raise Problem("unsupported") from None
    if b"\0" in raw or len(lines) > 4000:
        raise Problem("unsupported")
    return raw, lines


def replace(path, before, after):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        temp = Path(f.name)
        try:
            f.write(after)
            f.flush()
            os.fsync(f.fileno())
            f.close()
            temp.chmod(path.stat().st_mode & 0o777)
            if path.resolve() != path or read(path)[0] != before:
                raise Problem("changed")
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def previous(root, path, baseline):
    if not baseline or not re.fullmatch(r"[a-f0-9]{40,64}", baseline["commit"]):
        return None
    obj = baseline["commit"] + ":" + path.relative_to(root).as_posix()
    try:
        if int(git(root, "cat-file", "-s", obj)) <= LIMIT:
            lines = git(root, "cat-file", "blob", obj).splitlines()
            if len(lines) <= 4000:
                return lines
    except (Problem, ValueError):
        pass
    return None


def lint_fix(title, line, col):
    # Match the diagnostic code and the precise token together.
    for code, token in (("unnecessary_new", "new "), ("unnecessary_const", "const "),
                        ("unnecessary_non_null_assertion", "!"), ("unnecessary_this", "this.")):
        if title.rstrip().endswith(code) and line.startswith(token, col):
            return line[:col] + line[col + len(token):]
    if "expected_token" in title and "';'" in title and col == len(line):
        return line + ";"
    return None


def preview(host, data, state):
    key, directory = state["key"], state["directory"]
    row, finding = host.checks.finding(key, data, directory)
    i = data.get("point")
    if type(i) is not int or not 0 <= i < len(finding["locations"]):
        raise Problem("invalid")
    point = finding["locations"][i]
    path = source(directory, point["file"])
    raw, lines = read(path)
    n = point["line"] - 1
    if n >= len(lines) or len(lines[n]) > 1200:
        raise Problem("changed")
    current = [line.rstrip("\r\n") for line in lines]
    history, output = host.checks.history(key, row["id"])
    report = diagnosis(history, row["id"], output, host.store.projects[key]["name"])
    if not report:
        raise Problem("changed")
    base = report.get("baseline")
    old = previous(Path(state["path"]).resolve(), path, base)
    edits = []
    changes = None
    if old is not None:
        changes = "\n".join(unified_diff(old, current, "Commit " + base["commit"][:8],
                                         "Checkout", lineterm=""))
        if len(changes) > 12000:
            changes = changes[:12000] + "\n… Comparison reduced"
        for tag, a, b, c, d in SequenceMatcher(None, old, current).get_opcodes():
            if tag == "replace" and c <= n < d and b-a == d-c and len(old[a+n-c]) <= 1200:
                edits.append(("Line from the previous commit", old[a+n-c]))
    if row["mode"] == "analyze":
        fixed = lint_fix(finding["title"], current[n], point["column"]-1)
        if fixed is not None and all(fixed != value for _, value in edits):
            edits.insert(0, ("Correct Dart note", fixed))
    context = "\n".join(f"{j+1:4}  {current[j]}" for j in range(max(0,n-4), min(n+5,len(lines))))
    proposals = []
    for label, value in edits:
        token = digest(json.dumps([key, directory, state["commit"], state["branch"], row["id"],
                                   point, digest(raw), value]).encode())
        proposals.append(dict(label=label, token=token, before=current[n], after=value))
    return dict(file=point["file"], line=n+1, context=context[:16000], changes=changes,
                baseline=base, proposals=proposals, mode=row["mode"]), path, raw, lines


def database(host):
    db = sqlite3.connect(host.store.state / "repairs.sqlite3", timeout=2)
    db.row_factory = sqlite3.Row
    db.execute("""CREATE TABLE IF NOT EXISTS repairs(
        id TEXT PRIMARY KEY, project TEXT, directory TEXT, branch TEXT, sha TEXT,
        file TEXT, line INTEGER, original TEXT, applied TEXT, mode TEXT)""")
    return db


def last(host, key):
    if not (host.store.state / "repairs.sqlite3").exists():
        return None
    with closing(database(host)) as db:
        return db.execute("SELECT * FROM repairs WHERE project=? ORDER BY rowid DESC LIMIT 1", (key,)).fetchone()


def undo_info(host, key):
    try:
        item = last(host, key)
    except sqlite3.Error:
        return None
    if item and host.links.links().get(key):
        return {k:item[k] for k in ("id", "file", "line", "directory", "mode")}
    return None


def handle(host, data):
    key, action = data["key"], data["action"]
    checks = host.checks
    if checks.active or (checks.thread and checks.thread.is_alive()):
        raise Problem("busy")
    state = inspect(Path(host.links.links()[key]), host.store.projects, key)
    directory = state["directory"]
    if directory != data.get("directory"):
        raise Problem("changed")
    identity = (state["branch"], state["commit"])
    try:
        if action == "repairUndo":
            item = last(host, key)
            if (not item or item["id"] != data.get("token") or item["directory"] != directory
                    or (item["branch"], item["sha"]) != identity):
                raise Problem("changed")
            path = source(directory, item["file"])
            raw, lines = read(path)
            if digest(raw) != item["applied"]:
                raise Problem("changed")
            lines[item["line"]-1] = item["original"]
            replace(path, raw, "".join(lines).encode())
            with closing(database(host)) as db, db:
                db.execute("DELETE FROM repairs WHERE id=?", (item["id"],))
            return {"undone": True}
        info, path, raw, lines = preview(host, data, state)
        if action == "repairPreview":
            return info
        proposal = next((p for p in info["proposals"] if p["token"] == data.get("token")), None)
        if not proposal or action != "repairApply":
            raise Problem("changed")
        flutter()
        n = info["line"]-1
        original = lines[n]
        lines[n] = proposal["after"] + original[len(proposal["before"]):]
        after = "".join(lines).encode()
        repair_id = uuid4().hex
        # Commit the old line before replacing the file, even if the process exits.
        with closing(database(host)) as db, db:
            db.execute("INSERT INTO repairs VALUES (?,?,?,?,?,?,?,?,?,?)",
                       (repair_id, key, directory, *identity, info["file"], n+1,
                        original, digest(after), info["mode"]))
            db.execute("""DELETE FROM repairs WHERE project=? AND rowid NOT IN
                (SELECT rowid FROM repairs WHERE project=? ORDER BY rowid DESC LIMIT 20)""", (key,key))
        try:
            replace(path, raw, after)
        except (Problem, OSError):
            with closing(database(host)) as db, db:
                db.execute("DELETE FROM repairs WHERE id=?", (repair_id,))
            raise
        try:
            checks.start(key, info["mode"], directory, trigger="repair", expected=identity)
        except (Problem, OSError):
            return dict(applied=True, started=False)
        return dict(applied=True, started=True)
    except sqlite3.Error:
        raise Problem("storage") from None
