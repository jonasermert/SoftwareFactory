"""Scheduled Factory Bench series, sharing the monitor's serial worker."""
from pathlib import Path
import sqlite3
import time
from uuid import uuid4

from scripts.access import Denied
from scripts.desktop_checkouts import inspect
from scripts.github_api import Problem


def schema(db):
    db.execute("""CREATE TABLE IF NOT EXISTS bench_plans(
        project TEXT PRIMARY KEY, directory TEXT, branch TEXT, minutes INTEGER,
        mode TEXT, count INTEGER, minimum INTEGER, maximum INTEGER,
        due INTEGER, issue TEXT, revision TEXT)""")
    db.execute("""CREATE TABLE IF NOT EXISTS bench_history(
        id TEXT PRIMARY KEY, project TEXT, directory TEXT, branch TEXT, head TEXT,
        mode TEXT, count INTEGER, passed INTEGER, seconds REAL, started TEXT,
        minimum INTEGER, maximum INTEGER, warning TEXT)""")
    db.execute("CREATE INDEX IF NOT EXISTS bench_project ON bench_history(project, started)")


class Benchmarks:
    def __init__(self, monitor):
        self.monitor = monitor
        self.host = monitor.host

    def plans(self):
        if not self.monitor.path.exists():
            return {}
        with self.monitor.database() as db:
            return {r["project"]: dict(r) for r in db.execute("SELECT * FROM bench_plans ORDER BY due")}

    def archived(self):
        if not self.monitor.path.exists():
            return set()
        with self.monitor.database() as db:
            return {r[0] for r in db.execute("SELECT DISTINCT project FROM bench_history")}

    def handle(self, data):
        key = data.get("key")
        action = data["action"]
        if not isinstance(key, str) or key not in self.host.store.projects:
            raise Problem("invalid")
        with self.host.command:
            if action == "benchDisable":
                with self.monitor.database() as db:
                    db.execute("DELETE FROM bench_plans WHERE project=?", (key,))
            elif action == "benchEnable":
                if not self.host.tools:
                    raise Denied()
                path = self.host.links.links().get(key)
                if not path:
                    raise Problem("missing")
                limits = {"minutes": (60, 360, 720, 1440, 10080), "count": (3, 5, 10),
                          "minimum": range(1, 101), "maximum": range(0, 1801)}
                if (data.get("mode") not in ("analyze", "test") or
                        any(type(data.get(k)) is not int or data[k] not in allowed
                            for k, allowed in limits.items())):
                    raise Problem("invalid")
                row = inspect(Path(path), self.host.store.projects, key)
                if (row["branch"] != data.get("branch") or row["directory"] != data.get("directory")
                        or row["branch"].startswith("HEAD · ")):
                    raise Problem("changed")
                if row["changes"] or row["commit"] == "(initial)":
                    raise Problem("dirty")
                with self.monitor.database() as db:
                    db.execute("""INSERT OR REPLACE INTO bench_plans VALUES
                        (?,?,?,?,?,?,?,?,?,NULL,?)""", (key, row["directory"], row["branch"],
                        data["minutes"], data["mode"], data["count"], data["minimum"],
                        data["maximum"], int(time.time()) + data["minutes"] * 60, uuid4().hex))
                self.monitor.ensure_worker()
            with self.monitor.database() as db:
                plan = db.execute("SELECT * FROM bench_plans WHERE project=?", (key,)).fetchone()
                rows = db.execute("""SELECT branch, head, mode, count, passed, seconds, started,
                    minimum, maximum, warning FROM bench_history WHERE project=? ORDER BY rowid DESC""", (key,))
                return {"plan": public_plan(plan), "history": [dict(row) for row in rows]}

    def tick(self, now):
        for key, plan in self.plans().items():
            if self.monitor.stop.is_set() or self.host.checks.active or not self.host.tools:
                return
            if now < plan["due"]:
                continue
            try:
                self.run(plan, now)
            except (Problem, OSError, ValueError, KeyError, RuntimeError, sqlite3.Error) as exc:
                issue = str(exc) if isinstance(exc, Problem) else "storage"
                with self.monitor.database() as db:
                    db.execute("UPDATE bench_plans SET issue=? WHERE project=? AND revision=?",
                               (issue, key, plan["revision"]))

    def run(self, plan, now):
        key = plan["project"]
        checks = self.host.checks
        options = {"count": plan["count"]}
        results = []
        identity = (key, plan["revision"])
        for index in range(plan["count"]):
            with self.host.command:
                if self.monitor.stop.is_set() or not self.host.tools:
                    return
                with self.monitor.database() as db:
                    if index == 0:
                        if checks.active:
                            return
                        claimed = db.execute("""UPDATE bench_plans SET due=?, issue=NULL
                            WHERE project=? AND revision=? AND due=?""",
                            (now + plan["minutes"] * 60, *identity, plan["due"]))
                        if not claimed.rowcount:
                            return
                    elif not db.execute("SELECT 1 FROM bench_plans WHERE project=? AND revision=?",
                                        identity).fetchone():
                        return
                if index == 0:
                    path = self.host.links.links().get(key)
                    if not path:
                        raise Problem("missing")
                    row = inspect(Path(path), self.host.store.projects, key)
                    expected = (plan["branch"], row["commit"])
                launched = checks.start(key, plan["mode"], plan["directory"], bench=options,
                                        trigger="scheduledBench", expected=expected)
                task = checks.thread
            task.join()
            history, _ = checks.history(key, None)
            result = next((r for r in history if r["id"] == launched), None)
            if not result:
                raise Problem("storage")
            if result["status"] not in ("passed", "failed"):
                raise Problem(result["status"])
            results.append(result)
            options["previous"] = launched
        with self.monitor.database() as db:
            record(db, plan, results)

    def alerts(self, keys):
        if not self.monitor.path.exists():
            return []
        with self.monitor.database() as db:
            rows = db.execute("""SELECT id, project AS key, mode, started, warning,
                passed, count, seconds FROM bench_history WHERE warning != '' ORDER BY rowid DESC""")
            alerts = []
            for row in rows:
                if row["key"] in keys:
                    alerts.append(dict(row, status="warning"))
                    if len(alerts) == 20:
                        break
            return alerts


def public_plan(plan):
    return None if not plan else {k: plan[k] for k in (
        "branch", "mode", "minutes", "count", "minimum", "maximum", "due", "issue")}


def record(db, plan, results):
    key = plan["project"]
    group = (key, plan["directory"], plan["branch"], plan["mode"], plan["count"])
    prev = db.execute("""SELECT passed FROM bench_history WHERE project=? AND directory=?
        AND branch=? AND mode=? AND count=? ORDER BY rowid DESC LIMIT 1""", group).fetchone()
    passed = sum(r["status"] == "passed" for r in results)
    seconds = round(sum(r["seconds"] for r in results) / len(results), 4)
    reasons = []
    if passed * 100 < plan["minimum"] * plan["count"]:
        reasons.append("Quota under target")
    if plan["maximum"] and seconds > plan["maximum"]:
        reasons.append("Duration over time")
    if prev and passed < prev["passed"]:
        reasons.append("Success rate decreased")
    db.execute("""INSERT INTO bench_history VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)""",
               (results[0]["series"], *group[:3], results[0]["commit"], *group[3:],
                passed, seconds, results[0]["started"], plan["minimum"], plan["maximum"],
                " · ".join(reasons)))
    db.execute("""DELETE FROM bench_history WHERE project=? AND rowid NOT IN
        (SELECT rowid FROM bench_history WHERE project=? ORDER BY rowid DESC LIMIT 10000)""", (key, key))
