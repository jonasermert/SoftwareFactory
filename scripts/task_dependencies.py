"""Project-local prerequisites stored in task details. Derived flags are never persisted."""
import json


def validate_ids(ids):
    if (not isinstance(ids, list) or any(type(i) is not int or i <= 0 for i in ids)
            or len(ids) != len(set(ids))):
        raise ValueError("Requirements must be unique card IDs")


def resolve(tasks):
    """Topological traversal. A reopened ancestor also blocks completed intermediates."""
    waiting = {}
    ready = []
    for key, row in tasks.items():
        ids = row.get("dependsOn", [])
        validate_ids(ids)
        row["dependsOn"] = ids
        row["successors"] = []
        waiting[key] = len(ids)
        if not ids:
            ready.append(key)
    for key, row in tasks.items():
        for before in row["dependsOn"]:
            if before == key or before not in tasks or tasks[before]["project"] != row["project"]:
                raise ValueError("Only other cards of the same project are allowed")
            tasks[before]["successors"].append(key)
    while ready:
        key = ready.pop()
        row = tasks[key]
        row["blockers"] = [i for i in row["dependsOn"]
                           if tasks[i]["state"] != "done" or tasks[i]["blockers"]]
        row["blocked"] = bool(row["blockers"])
        row["archiveLocked"] = bool(row["successors"]) and row["state"] != "done"
        if row.get("archived") and row["archiveLocked"]:
            raise ValueError("Open requirements cannot be archived")
        for after in row["successors"]:
            waiting[after] -= 1
            if not waiting[after]:
                ready.append(after)
    if any(waiting.values()):
        raise ValueError("This dependency would create a cycle")
    return tasks


def read_graph(db, project=None):
    sql = "SELECT id,project,state,details FROM tasks"
    rows = db.execute(sql) if project is None else db.execute(sql + " WHERE project=?", (project,))
    cards = {}
    for key, scope, state, details in rows:
        meta = json.loads(details)
        cards[key] = dict(project=scope, state=state, archived=meta.get("archived", False),
                          dependsOn=meta.get("dependsOn", []))
    return resolve(cards)


def check_write(db, project, task, previous, moved):
    graph = read_graph(db, project)
    row = graph[task]
    if any(graph[i]["archived"] for i in set(row["dependsOn"]) - set(previous)):
        raise ValueError("Archived cards cannot be relinked")
    if moved and row["state"] != "todo" and row["blocked"]:
        raise ValueError("First, get the open requirements done")
