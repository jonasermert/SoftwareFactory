"""Opt-in local Flutter schedules. One serial worker per dashboard process."""
from contextlib import closing, contextmanager
import json
from pathlib import Path
import sqlite3
from threading import Event, Thread
import time

from scripts.access import Denied
from scripts import benchmark
from scripts.desktop_checkouts import git, inspect
from scripts.github_api import Problem

INTERVALS = (15, 30, 60, 180, 360, 720, 1440)
MODES = {"analyze": ("analyze",), "test": ("test",), "both": ("analyze", "test")}
BAD = ("error", "failed", "timeout", "blocked")


class Monitor:
    def __init__(self, overview):
        self.host = overview
        self.checks = overview.checks
        self.path = overview.store.state / ("windows-monitor.sqlite3" if overview.desktop else "web-monitor.sqlite3")
        self.stop = Event()
        self.thread = None
        self.bench = benchmark.Benchmarks(self)
        self.issue = None
        if self.path.is_file() and overview.tools:
            self.ensure_worker()

    @contextmanager
    def database(self):
        with closing(sqlite3.connect(self.path, timeout=2)) as db, db:
            db.row_factory = sqlite3.Row
            db.execute("""CREATE TABLE IF NOT EXISTS plans(
                project TEXT PRIMARY KEY, directory TEXT, branch TEXT, minutes INTEGER,
                mode TEXT, watch INTEGER, head TEXT, due INTEGER, issue TEXT, revision INTEGER)""")
            benchmark.schema(db)
            yield db

    def ensure_worker(self):
        if not self.thread and not self.stop.is_set():
            self.thread = Thread(target=self.loop, daemon=True)
            self.thread.start()

    def loop(self):
        while not self.stop.wait(30):
            try:
                self.tick(int(time.time()))
                self.issue = None
            except Exception:
                self.issue = "storage"

    def close(self):
        self.stop.set()
        with self.host.command:
            self.checks.close()

    def plans(self):
        if not self.path.is_file():
            return {}
        with self.database() as db:
            return {r["project"]:dict(r) for r in db.execute("SELECT * FROM plans ORDER BY due")}

    def configure(self, key, data):
        if not self.host.tools and data["action"] != "disable":
            raise Denied()
        if data["action"] == "disable":
            with self.database() as db:
                db.execute("DELETE FROM plans WHERE project=?", (key,))
            return
        if (type(data.get("minutes")) is not int or data["minutes"] not in INTERVALS
                or data.get("mode") not in MODES or type(data.get("watch")) is not bool):
            raise Problem("invalid")
        path = self.host.links.links().get(key)
        if not path:
            raise Problem("missing")
        row = inspect(Path(path), self.host.store.projects, key)
        if (row["directory"] != data.get("directory") or row["branch"] != data.get("branch")
                or row["branch"].startswith("HEAD · ")):
            raise Problem("changed")
        now = int(time.time())
        with self.database() as db:
            db.execute("INSERT OR REPLACE INTO plans VALUES (?,?,?,?,?,?,?,?,?,?)",
                       (key, row["directory"], row["branch"], data["minutes"], data["mode"],
                        data["watch"], row["commit"], now + data["minutes"] * 60, None, time.time_ns()))
        self.ensure_worker()

    def mark(self, plan, issue):
        with self.database() as db:
            db.execute("UPDATE plans SET issue=? WHERE project=? AND revision=?",
                       (issue, plan["project"], plan["revision"]))

    def tick(self, now):
        if not self.host.tools or self.stop.is_set():
            return
        self.bench.tick(now)
        for key, plan in self.plans().items():
            if self.stop.is_set() or self.checks.active:
                return
            try:
                root = self.host.links.links().get(key)
                if not root:
                    raise Problem("missing")
                if now < plan["due"]:
                    if not plan["watch"]:
                        continue
                    sha = git(Path(root), "rev-parse", "--verify", "--quiet", "HEAD", optional=True)
                    if not sha or sha == plan["head"]:
                        if plan["issue"]:
                            self.mark(plan, None)
                        continue
                row = inspect(Path(root), self.host.store.projects, key)
                if row["branch"] != plan["branch"] or row["directory"] != plan["directory"]:
                    raise Problem("changed")
                if now < plan["due"] and row["commit"] == plan["head"]:
                    continue
                trigger = "commit" if row["commit"] != plan["head"] and plan["watch"] else "timer"
                for index, mode in enumerate(MODES[plan["mode"]]):
                    with self.host.command:
                        if self.stop.is_set():
                            return
                        with self.database() as db:
                            current = db.execute("SELECT * FROM plans WHERE project=?", (key,)).fetchone()
                            if not current or current["revision"] != plan["revision"]:
                                break
                            if not index:
                                # Claim the due slot once even if two processes share a profile.
                                claimed = db.execute("""UPDATE plans SET due=?, head=?, issue=NULL
                                    WHERE project=? AND revision=? AND due=? AND head=?""",
                                    (now + plan["minutes"] * 60, row["commit"], key,
                                     plan["revision"], plan["due"], plan["head"]))
                                if not claimed.rowcount:
                                    break
                            self.checks.start(key, mode, row["directory"], trigger=trigger,
                                              expected=(row["branch"], row["commit"]))
                            task = self.checks.thread
                    task.join()
                    if self.checks.cancel.is_set():
                        break
            except Problem as exc:
                if str(exc) == "busy":
                    return
                self.mark(plan, str(exc))
            except (OSError, ValueError, KeyError, StopIteration, RuntimeError):
                self.mark(plan, "unreadable")

    def summaries(self, keys):
        if not self.checks.db.exists() or not keys:
            return []
        with closing(sqlite3.connect(self.checks.db.resolve().as_uri()+"?mode=ro", uri=True, timeout=1)) as db:
            rows = db.execute(
                "SELECT project,summary FROM checks ORDER BY rowid DESC")
            summaries = (json.loads(raw) for key, raw in rows if key in keys)
            return [row for row in summaries if not row.get("target")]

    def alerts(self):
        try:
            keys = self.host.store.projects if self.host.desktop else self.host.links.links()
            failures = [{k:r[k] for k in ("key","id","mode","started","status")} for r in self.summaries(keys)
                        if r["status"] in BAD and not r.get("scheduled")]
            return sorted(failures + self.bench.alerts(keys),
                          key=lambda r: r["started"], reverse=True)[:20]
        except (sqlite3.Error, KeyError, ValueError, OSError):
            return []

    def handle(self, data, user):
        if user["role"] != "admin":
            raise Denied()
        key = data.get("key")
        action = data.get("action")
        if action in ("benchStatus", "benchEnable", "benchDisable"):
            return self.bench.handle(data)
        if action == "preview":
            if not self.host.tools or not isinstance(key, str) or key not in self.host.links.links():
                raise Denied()
            row = inspect(Path(self.host.links.links()[key]), self.host.store.projects, key)
            if row["branch"].startswith("HEAD · "):
                raise Problem("changed")
            return {"branch": row["branch"], "directory": row["directory"]}
        if action in ("enable", "disable"):
            if not isinstance(key, str):
                raise Problem("invalid")
            with self.host.command:
                self.configure(key, data)
        elif action != "status":
            raise Problem("invalid")
        links = self.host.links.links()
        plans = self.plans()
        benchmarks = self.bench.plans()
        archived = self.bench.archived()
        keys = set(links) | set(plans) | set(benchmarks)
        if self.host.desktop:
            keys.update(self.host.store.projects)
        groups = {}
        for r in self.summaries(keys):
            if r.get("mode") == "coverage":
                r["mode"] = "test"
            groups.setdefault(r["key"], []).append(r)
        # Reports also supply read-only statistics on Docker hosts without a local SDK.
        for report in self.host.store.recent_runs():
            key = report["project"]
            for step in report.get("steps", []):
                if step["name"] not in ("flutter test", "flutter analyze") or step["status"]=="skipped":
                    continue
                stamp = report["recordedAt"].replace(" ", "T", 1).replace(" UTC", "+00:00")
                groups.setdefault(key, []).append(dict(mode=step["name"].split()[-1], trigger="report",
                    seconds=step.get("seconds",0), started=stamp, commit=report["head"],
                    status="passed" if step["status"]=="repaired" else step["status"]))
                keys.add(key)
        rows = []
        active = self.checks.active
        for key in sorted(keys):
            project = self.host.store.projects.get(key)
            if not project or not project["type"].startswith("flutter-"):
                continue
            records = groups.get(key, [])
            runs = sorted((r for r in records if r["mode"] in ("analyze", "test")),
                          key=lambda r:r["started"], reverse=True)[:50]
            deps = next((r for r in records if r["mode"] == "outdated"), None)
            plan = plans.get(key)
            if not records and key not in links and not plan and key not in benchmarks and key not in archived:
                continue
            directory = str((Path(links[key]) / project.get("directory",".")).resolve()) if key in links else None
            rows.append(dict(key=key, history=any(r.get("trigger") != "report" for r in records), repository=project["repository"], directory=directory,
                plan=None if not plan else {k:plan[k] for k in ("mode","minutes","watch","due","branch","issue")},
                benchmark=benchmark.public_plan(benchmarks.get(key)),
                benchmarkHistory=key in archived,
                active=active["mode"] if active and active["key"] == key else None,
                passed=sum(r["status"]=="passed" for r in runs),
                failed=sum(r["status"] in BAD for r in runs),
                cancelled=sum(r["status"]=="cancelled" for r in runs),
                seconds=round(sum(r["seconds"] for r in runs),1),
                last=None if not runs else {k:runs[0].get(k) for k in ("started","commit","mode","status","trigger")},
                dependencies=None if not deps else {k:deps.get(k) for k in ("started","status","packages")}))
        return dict(rows=rows, tools=self.host.tools, issue=self.issue)
