"""Private board filters. Never persist result rows or accept an owner from the client."""
import json
import re

ACTIONS = ("saveView", "deleteView", "defaultView", "openView")
FIELDS = {"project", "priority", "overdue", "blocked", "archive", "milestone", "agent", "search", "sort"}


class ViewConflict(Exception):
    pass


def schema(db):
    db.execute("""CREATE TABLE IF NOT EXISTS board_views(
        id INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT NOT NULL REFERENCES accounts(name),
        name TEXT NOT NULL COLLATE NOCASE, filters TEXT NOT NULL, revision INTEGER NOT NULL,
        startup INTEGER NOT NULL CHECK(startup IN (0,1)), UNIQUE(owner,name))""")
    db.execute("CREATE UNIQUE INDEX IF NOT EXISTS one_startup ON board_views(owner) WHERE startup=1")


def require(ok):
    if not ok:
        raise ValueError("Invalid view")


def validate(name, filters):
    require(isinstance(name, str) and 0 < len(name.strip()) <= 60 and name.isprintable())
    require(type(filters) is dict and set(filters) == FIELDS)
    for k in ("overdue", "blocked", "archive"):
        require(type(filters[k]) is bool)
    for k in FIELDS - {"overdue", "blocked", "archive"}:
        require(isinstance(filters[k], str) and len(filters[k]) <= 200 and filters[k].isprintable())
    require(filters["priority"] in ("", "low", "normal", "high", "critical"))
    require(filters["sort"] in ("newest", "oldest", "due", "priority"))
    require(re.fullmatch(r"(?:backlog|[1-9][0-9]{0,17})?", filters["milestone"]))
    require(not filters["project"] or re.fullmatch("[a-z0-9][a-z0-9-]*", filters["project"]))


def reason(db, filters, user, projects):
    def allowed(key):
        return key in projects and projects[key].get("available", True) and (
            user["role"] == "admin" or key in user["projects"])
    project = filters["project"]
    if project and not allowed(project):
        return "project"
    if filters["milestone"].isdigit():
        row = db.execute("SELECT project,closed FROM milestones WHERE id=?", (int(filters["milestone"]),)).fetchone()
        if not row:
            return "missing"
        if not allowed(row[0]) or project and row[0] != project:
            return "project"
        if row[1]:
            return "closed"
    return None


def personal(db, user, projects):
    result = []
    for key, name, raw, rev, startup in db.execute(
            "SELECT id,name,filters,revision,startup FROM board_views WHERE owner=? ORDER BY name", (user["name"],)):
        filters = json.loads(raw)
        problem = reason(db, filters, user, projects)
        result.append(dict(id=key, name=name, revision=rev, startup=bool(startup), reason=problem,
                           filters=None if problem else filters))
    return result


def change(db, user, projects, data):
    owner = user["name"]
    action = data["action"]
    key = data.get("view")
    if action == "openView":
        require(set(data) == {"action","view"} and type(key) is int)
        if not db.execute("SELECT 1 FROM board_views WHERE owner=? AND id=?", (owner,key)).fetchone():
            raise ViewConflict()
        return
    base = {"action", "view", "revision"}
    require(set(data) == (base | {"name","filters"} if action == "saveView" else base))
    if key is not None:
        require(type(key) is int and type(data["revision"]) is int)
        if not db.execute("SELECT 1 FROM board_views WHERE owner=? AND id=? AND revision=?",
                          (owner,key,data["revision"])).fetchone():
            raise ViewConflict()
    else:
        require(data["revision"] is None and action != "deleteView")
    if action == "deleteView":
        db.execute("DELETE FROM board_views WHERE owner=? AND id=?", (owner,key))
    elif action == "defaultView":
        db.execute("UPDATE board_views SET startup=0,revision=revision+1 WHERE owner=? AND startup=1", (owner,))
        if key is not None:
            db.execute("UPDATE board_views SET startup=1,revision=revision+1 WHERE owner=? AND id=?", (owner,key))
    else:
        name, filters = data["name"], data["filters"]
        validate(name,filters)
        require(not reason(db,filters,user,projects))
        raw = json.dumps(filters, sort_keys=True)
        if db.execute("SELECT 1 FROM board_views WHERE owner=? AND name=? AND id IS NOT ?",
                      (owner,name.strip(),key)).fetchone():
            raise ViewConflict()
        if key is None:
            db.execute("INSERT INTO board_views(owner,name,filters,revision,startup) VALUES(?,?,?,1,0)",
                       (owner,name.strip(),raw))
        else:
            db.execute("UPDATE board_views SET name=?,filters=?,revision=revision+1 WHERE owner=? AND id=?",
                       (name.strip(),raw,owner,key))


def validate_backup(db):
    for key, owner, name, raw, revision, startup in db.execute("SELECT * FROM board_views"):
        require(type(key) is int and key>0 and type(revision) is int and revision>0 and startup in (0,1))
        require(db.execute("SELECT 1 FROM accounts WHERE name=?", (owner,)).fetchone())
        validate(name,json.loads(raw))
