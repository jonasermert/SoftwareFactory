"""Local sprint planning. Call writes inside the board's immediate transaction."""
from datetime import date, datetime, timezone
import hashlib
import json
import re

from scripts import task_dependencies


class PlanConflict(Exception):
    """The preview is no longer current."""


def schema(db):
    db.execute("""CREATE TABLE IF NOT EXISTS milestones(
        id INTEGER PRIMARY KEY, project TEXT NOT NULL, goal TEXT NOT NULL,
        start TEXT NOT NULL, end TEXT NOT NULL, revision INTEGER NOT NULL,
        closed INTEGER NOT NULL CHECK(closed IN (0,1)))""")
    db.execute("""CREATE TABLE IF NOT EXISTS milestone_tasks(
        task INTEGER PRIMARY KEY REFERENCES tasks(id),
        milestone INTEGER NOT NULL REFERENCES milestones(id))""")


def require(ok):
    if not ok:
        raise ValueError("Invalid sprint planning")


def positive(value):
    return type(value) is int and value > 0


def period(goal, start, end):
    require(isinstance(goal, str) and 0 < len(goal.strip()) <= 140)
    for value in (start, end):
        require(isinstance(value, str) and date.fromisoformat(value).isoformat() == value)
    require(start <= end)


def overview(db, cards, today=None):
    today = today or datetime.now(timezone.utc).date().isoformat()
    plans = {}
    for key, project, goal, start, end, revision, closed in db.execute(
            "SELECT id,project,goal,start,end,revision,closed FROM milestones ORDER BY closed,start,id"):
        require(positive(key) and positive(revision) and closed in (0, 1)
                and isinstance(project, str) and re.fullmatch("[a-z0-9][a-z0-9-]*", project))
        period(goal, start, end)
        plans[key] = dict(id=key, project=project, goal=goal, start=start, end=end,
                          revision=revision, closed=bool(closed), cards=[], pending=[],
                          total=0, done=0, blocked=0, overdue=0, archived=0)
    for row in cards.values():
        row["milestone"] = None
    for task, key in db.execute("SELECT task,milestone FROM milestone_tasks ORDER BY task"):
        require(task in cards and key in plans)
        row, plan = cards[task], plans[key]
        require(row["project"] == plan["project"] and row["milestone"] is None)
        row["milestone"] = key
        plan["cards"].append(task)
        if row.get("archived"):
            plan["archived"] += 1
            continue
        plan["total"] += 1
        plan["blocked"] += int(row["blocked"])
        if row["state"] == "done":
            plan["done"] += 1
        else:
            plan["pending"].append(task)
            if row.get("due") and row["due"] < today:
                plan["overdue"] += 1
    for plan in plans.values():
        versions = [(n, cards[n]["revision"], sorted(cards[n]["blockers"])) for n in plan["cards"]]
        plan["token"] = hashlib.sha256(json.dumps([plan, versions], sort_keys=True).encode()).hexdigest()
    return plans


def read(db):
    cards = {}
    for key, project, state, revision, details in db.execute(
            "SELECT id,project,state,revision,details FROM tasks"):
        cards[key] = dict(json.loads(details), project=project, state=state, revision=revision)
    task_dependencies.resolve(cards)
    return cards, overview(db, cards)


def assign(db, task, target):
    if target is None:
        db.execute("DELETE FROM milestone_tasks WHERE task=?", (task,))
    else:
        db.execute("""INSERT INTO milestone_tasks(task,milestone) VALUES (?,?)
                      ON CONFLICT(task) DO UPDATE SET milestone=excluded.milestone""", (task, target))
    db.execute("UPDATE tasks SET revision=revision+1 WHERE id=?", (task,))
    message = "Back to the backlog" if target is None else f"Milestone #{target}"
    db.execute("INSERT INTO task_events(task,kind,message) VALUES (?,?,?)", (task, "milestone", message))


def change(db, data, projects, authorize, record):
    action, project = data["action"], data.get("project")
    require(isinstance(project, str) and project in projects)
    if authorize:
        authorize(db, project)
    cards, plans = read(db)
    key = data.get("milestone")
    plan = None
    if key is not None:
        require(positive(key) and key in plans and plans[key]["project"] == project)
        plan = plans[key]
        if plan["closed"]:
            if action == "closeMilestone" and data.get("confirm") is True:
                return key
            raise PlanConflict()
        if data.get("token") != plan["token"]:
            raise PlanConflict()
    if action == "closeMilestone":
        require(plan and set(data) == {"action", "project", "milestone", "token", "confirm", "target", "targetToken"}
                and data["confirm"] is True)
        target = data["target"]
        if target is not None:
            require(positive(target) and target in plans)
            dest = plans[target]
            require(dest["project"] == project and dest["start"] > plan["end"] and not dest["closed"])
            if data["targetToken"] != dest["token"]:
                raise PlanConflict()
        else:
            require(data["targetToken"] is None)
        for task in plan["pending"]:
            assign(db, task, target)
        if target and plan["pending"]:
            db.execute("UPDATE milestones SET revision=revision+1 WHERE id=?", (target,))
        db.execute("UPDATE milestones SET closed=1, revision=revision+1 WHERE id=?", (key,))
    else:
        require(action == "saveMilestone" and set(data) == {
            "action", "project", "milestone", "token", "goal", "start", "end", "cards"})
        goal, start, end = data["goal"], data["start"], data["end"]
        period(goal, start, end)
        require(isinstance(data["cards"], list))
        selected = set()
        for item in data["cards"]:
            require(type(item) is dict and set(item) == {"id", "revision"} and positive(item["id"])
                    and positive(item["revision"]) and item["id"] not in selected)
            task = item["id"]
            require(task in cards and cards[task]["project"] == project)
            row = cards[task]
            if row["revision"] != item["revision"] or row["milestone"] not in (None, key) or row.get("archived"):
                raise PlanConflict()
            selected.add(task)
        old = {i for i in plan["cards"] if not cards[i].get("archived")} if plan else set()
        if plan:
            db.execute("UPDATE milestones SET goal=?, start=?, end=?, revision=revision+1 WHERE id=?",
                       (goal.strip(), start, end, key))
        else:
            require(data["token"] is None)
            key = db.execute("""INSERT INTO milestones(project,goal,start,end,revision,closed)
                                VALUES(?,?,?,?,1,0)""", (project, goal.strip(), start, end)).lastrowid
        for task in old ^ selected:
            assign(db, task, key if task in selected else None)
    if record:
        record(db, key, action)
    return key
