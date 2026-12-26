"""Link a task to a verified GitHub issue. No remote writes."""
from datetime import datetime, timezone
import re

from scripts.access import Denied, audit

REPO = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[a-zA-Z0-9][a-zA-Z0-9._-]*", re.ASCII)


def schema(db):
    db.execute("""CREATE TABLE IF NOT EXISTS issue_links(
        task INTEGER PRIMARY KEY REFERENCES tasks(id),
        repository_id INTEGER NOT NULL, number INTEGER NOT NULL,
        repository TEXT NOT NULL, fetched TEXT NOT NULL,
        UNIQUE(repository_id, number))""")


def positive(value):
    return type(value) is int and 0 < value < 2**53


def validate(repository_id, number, repository, fetched):
    if (not positive(repository_id) or not positive(number) or not REPO.fullmatch(repository)
            or not datetime.fromisoformat(fetched).tzinfo):
        raise ValueError("Invalid issue source")


def attach(db, tasks, unavailable):
    now = datetime.now(timezone.utc)
    for task, repo_id, number, repo, fetched in db.execute(
            "SELECT task,repository_id,number,repository,fetched FROM issue_links"):
        row = tasks[task]
        age = (now - datetime.fromisoformat(fetched)).total_seconds()
        row["issue"] = dict(repositoryId=repo_id, number=number, repository=repo,
                            fetchedAt=fetched, stale=row["project"] in unavailable or not 0 <= age < 60)


def existing(db, key, repo_id, number):
    found = db.execute("""SELECT t.id,t.project FROM issue_links l JOIN tasks t ON t.id=l.task
                          WHERE l.repository_id=? AND l.number=?""", (repo_id, number)).fetchone()
    if found and found[1] != key:
        raise Denied()
    return found[0] if found else None


def handle(store, user, data, identity):
    key = data.get("project")
    importing = set(data) != {"project"}
    if not isinstance(key, str):
        raise ValueError("project")
    if importing:
        if user["role"] == "viewer":
            raise Denied()
        if (set(data) != {"project", "action", "confirm", "repositoryId", "number", "title"}
                or data["action"] != "importIssue" or data["confirm"] is not True
                or not positive(data["repositoryId"]) or not positive(data["number"])):
            raise ValueError("issue")
    catalog = store.overview.catalog
    project = store.projects.get(key)
    if not project or not project.get("available", True):
        view = {"status": "disabled"}
    elif catalog and catalog.data["mode"] != "off":
        view = catalog.summary(key)
    else:
        view = store.github.get(key)
    repo_id = view.get("repositoryId")
    if view["status"] != "ok" or not positive(repo_id):
        if project:
            store.board.unavailable.add(key)
        if importing:
            return {"error": "Issue not available. Refresh GitHub."}
        return view
    repo, fetched = view["repository"], view["fetchedAt"]
    if (repo.lower() != project["repository"].lower()
            or project.get("id", repo_id) != repo_id):
        raise Denied()
    repo = view.get("canonical", repo)
    issues = [dict(item) for item in view["issues"]]
    for item in issues:
        validate(repo_id, item["number"], repo, fetched)

    def authorize(db, project_key):
        actor = identity(db)
        if (actor["sid"] != user["sid"] or actor["role"] == "viewer" and importing
                or actor["role"] != "admin" and project_key not in actor["projects"]):
            raise Denied()

    store.board.unavailable.discard(key)
    if not importing:
        with store.access.transaction() as db:
            authorize(db, key)
            for item in issues:
                task = existing(db, key, repo_id, item["number"])
                if task:
                    item["taskId"] = task
                    db.execute("UPDATE issue_links SET repository=?, fetched=? WHERE task=?",
                               (repo, fetched, task))
        return dict(view, issues=issues)

    selected = next((i for i in issues if i["number"] == data["number"]), None)
    if repo_id != data["repositoryId"] or not selected or selected["title"] != data["title"]:
        return {"error": "Changed preview. Refresh GitHub."}
    number = selected["number"]
    task = store.board.change(dict(project=key, title=selected["title"].strip()[:140]),
                              authorize=authorize, issue=(repo_id, number, repo, fetched),
                              record=lambda db, task, kind: audit(db, user["name"], "task.issue", str(task)))
    return {"taskId": task}
