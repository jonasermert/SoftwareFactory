"""Scoped dashboard summaries and explicit host-side developer tools."""
from contextlib import closing
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
from threading import Lock, Thread

from scripts import repairs, quality_dashboard, acceptance_report, setup_check
from scripts.dependencies import Manager
from scripts.security_center import SecurityCenter
from scripts.release_manager import ReleaseManager, ACTIONS as RELEASE_ACTIONS
from scripts.access import Denied, audit
from scripts.diagnostics import source
from scripts.desktop_checkouts import identify, inspect, launch, editor_args
from scripts.desktop_checks import Checks
from scripts.github_api import Problem
from scripts.github_view import github_client
from scripts.monitoring import Monitor


class WebLinks:
    """Only the operator can choose which filesystem roots the web API may use."""
    def __init__(self, store):
        self.store = store
        self.paths = {}
        config = os.getenv("FACTORY_WEB_CHECKOUTS")
        if config:
            data = json.loads(Path(config).read_text(encoding="utf-8"))
            if not isinstance(data, dict):
                raise ValueError("Invalid FACTORY_WEB_CHECKOUTS")
            for key, path in data.items():
                if key not in store.projects or not isinstance(path, str) or not Path(path).is_absolute():
                    raise ValueError("Invalid FACTORY_WEB_CHECKOUTS entry")
                self.paths[key] = str(Path(path).resolve())

    def links(self):
        return dict(self.paths)


def open_editor(editor, folder, point=None):
    if editor not in ("idea64.exe", "Cursor.exe"):
        raise Problem("editor")
    if os.name == "nt":
        return launch(editor, folder, point) if point else launch(editor, folder)
    if sys.platform == "darwin":
        args = ["/usr/bin/open", "-a", "Cursor" if editor == "Cursor.exe" else "IntelliJ IDEA"]
        if point:
            args[1] = "-na"
            args.append("--args")
    else:
        binary = shutil.which("cursor" if editor == "Cursor.exe" else "idea")
        if not binary or not Path(binary).is_absolute():
            raise Problem("editor")
        args = [binary]
    try:
        subprocess.Popen([*args, *editor_args(editor, folder, point)], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        raise Problem("editor") from None


def counts(client, projects):
    # totalCount is independent of the 20 most recent entries in the detail view.
    names = list(projects)
    result = {}
    for offset in range(0, len(names), 12):
        batch = names[offset:offset+12]
        fields = []
        for i, key in enumerate(batch):
            owner, name = projects[key]["repository"].split("/")
            fields.append(f"p{i}: repository(owner:{json.dumps(owner)},name:{json.dumps(name)})"
                          "{ nameWithOwner databaseId isFork pullRequests(states:[OPEN]) { totalCount }"
                          " issues(states:[OPEN]) { totalCount } }")
        try:
            raw = client.api("graphql", {"query": "query ProjectOverview { " + " ".join(fields) + " }"})
            errors = raw.get("errors", [])
            if any(not e.get("path") for e in errors):
                continue
            failed = {e["path"][0] for e in errors}
            for i, key in enumerate(batch):
                alias = f"p{i}"
                node = raw["data"].get(alias)
                if not node or alias in failed:
                    continue
                project = projects[key]
                if (node.get("isFork") is not False or
                        node.get("nameWithOwner", "").lower() != project["repository"].lower() or
                        ("id" in project and node.get("databaseId") != project["id"])):
                    continue
                pulls = node["pullRequests"]["totalCount"]
                issues = node["issues"]["totalCount"]
                if all(type(n) is int and n >= 0 for n in (pulls, issues)):
                    result[key] = dict(pulls=pulls, issues=issues, status="ok",
                                       fetchedAt=datetime.now(timezone.utc).isoformat(timespec="seconds"))
        except (Problem, TypeError, KeyError, AttributeError, ValueError):
            continue
    return result


def latest_checks(path, allowed):
    result = {}
    if not path.is_file() or not allowed:
        return result
    with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=1)) as db:
        for key, raw in db.execute("SELECT project, summary FROM checks ORDER BY rowid DESC"):
            if key not in allowed:
                continue
            item = json.loads(raw)
            if item.get("mode") == "coverage":
                item["mode"] = "test"
            if item.get("target") or item["mode"] not in ("analyze", "test"):
                continue
            by_mode = result.setdefault(key, {})
            by_mode.setdefault(item["mode"], {k: item[k] for k in
                ("status", "started", "commit", "changes", "seconds")})
    return result


class Overview:
    def __init__(self, store, checkouts=None, checks=None, catalog=None):
        self.store = store
        self.catalog = catalog
        self.desktop = catalog is not None
        self.links = checkouts if self.desktop else WebLinks(store)
        self.checks = checks if self.desktop else Checks(self.links)
        self.tools = self.desktop or os.getenv("FACTORY_WEB_TOOLS") == "1"
        self.lock = Lock()
        self.command = Lock()
        self.thread = None
        self.local = {}
        self.remote = {}
        self.failure = False
        self.dependencies = Manager(self)
        self.security = SecurityCenter(self)
        self.releases = ReleaseManager(self)
        self.monitor = Monitor(self)

    def execute(self, data, user):
        key = data.get("key")
        if (user["role"] != "admin" or not self.tools or not isinstance(key, str)
                or key not in self.links.links()):
            raise Denied()
        with self.command:
            if data.get("action") in repairs.ACTIONS:
                return repairs.handle(self, data)
            if data.get("action") in ("open", "source", "task"):
                root = Path(self.links.links()[key])
                found, directory = identify(root, self.store.projects)
                if found != key or str(directory) != data.get("directory"):
                    raise Problem("changed")
                if data["action"] == "open":
                    open_editor(data.get("editor"), directory)
                    return {"ok": True}
                row, finding = self.checks.finding(key, data, directory)
                if data["action"] == "task":
                    details = [finding["hint"], "Commit " + row["commit"]]
                    details.extend(f"{p['file']}:{p['line']}:{p['column']}" for p in finding["locations"])
                    title = "Flutter · " + finding["category"]
                    if finding["locations"]:
                        title += " · " + Path(finding["locations"][0]["file"]).name
                    task = self.store.board.change(
                        dict(project=key, title=title[:140],
                             description="\n".join(details)),
                        record=lambda db, task, kind: audit(db, user["name"], "task." + kind, str(task)))
                    return {"task": task}
                index = data.get("point")
                if type(index) is not int or not 0 <= index < len(finding["locations"]):
                    raise Problem("invalid")
                p = finding["locations"][index]
                open_editor(data.get("editor"), directory,
                            (source(directory, p["file"]), p["line"], p["column"]))
                return {"ok": True}
            if data.get("action") not in ("status", "start", "cancel", "rerun"):
                raise ValueError()
            result = self.checks.handle(data)
            if data.get("action") == "status":
                result["undo"] = repairs.undo_info(self, key)
            return result

    def refresh(self, links, projects, targets, connected):
        try:
            for key, path in links.items():
                try:
                    row = inspect(Path(path), projects, key)
                except Exception:
                    row = {"error": True}
                with self.lock:
                    self.local[key] = (path, row)
            if targets:
                try:
                    client = self.catalog.client() if connected else github_client()
                    fresh = counts(client, targets)
                except Exception:
                    fresh = {}
                with self.lock:
                    for key, p in targets.items():
                        identity = (key, p["repository"], connected)
                        old = self.remote.get(identity, {})
                        self.remote[identity] = fresh.get(key) or (
                            dict(old, status="stale") if "fetchedAt" in old else {"status":"unavailable"})
        except Exception:
            with self.lock:
                self.failure = True

    def handle(self, data, user):
        if data.get("action") in ("backups", "createBackup", "probeBackup"):
            from scripts.backups import handle
            return handle(self.store, data, user)
        if data == {"action": "setupCheck"}:
            return setup_check.inspect(self, user)
        if data.get("action") in ("acceptance", "importAcceptance"):
            return acceptance_report.handle(self, data, user)
        if data.get("action") in RELEASE_ACTIONS:
            return self.releases.handle(data, user)
        if data.get("action") in ("security", "securityStatus", "securityRefresh"):
            return self.security.handle(data, user)
        if data.get("action") in ("packages", "preparePackage", "packageStatus", "cancelPackage", "applyPackage"):
            return self.dependencies.handle(data, user)
        if data.get("action") == "open":
            return self.execute(data, user)
        if data not in ({"action":"refresh"}, {"action":"status"}, {"action":"quality"}):
            raise ValueError()
        admin = user["role"] == "admin"
        projects = {k: p for k, p in self.store.projects.items()
                    if p["type"].startswith("flutter-") and (admin or k in user["projects"])}
        connected = bool(self.desktop and self.catalog.data["mode"] != "off")
        targets = {k: p for k, p in projects.items() if p.get("available", True)
                   and (admin if connected else self.store.github.targets.get(k) == p["repository"])}
        links = {k: path for k, path in self.links.links().items() if k in projects} if admin else {}
        if data["action"] == "quality":
            return quality_dashboard.portfolio(self, projects, links, admin)
        checks = {}
        history_error = False
        if admin:
            try:
                checks = latest_checks(self.checks.db.resolve(), projects if self.desktop else links)
            except (OSError, sqlite3.Error, KeyError, TypeError, ValueError):
                history_error = True
        reports = {}
        # Reports are newest-first. Keep the latest result of each command,
        # even when the most recent report only ran one of the two checks.
        for report in self.store.recent_runs():
            key = report["project"]
            if key not in projects:
                continue
            reports.setdefault(key, {k: report[k] for k in ("head", "recordedAt", "status")})
            stamp = report["recordedAt"].replace(" ", "T", 1).replace(" UTC", "+00:00")
            modes = checks.setdefault(key, {})
            for step in report.get("steps", []):
                if step["name"] not in ("flutter test", "flutter analyze") or step["status"] == "skipped":
                    continue
                mode = step["name"].split()[-1]
                if mode not in modes or modes[mode]["started"] < stamp:
                    modes[mode] = dict(status=step["status"], started=stamp, commit=report["head"],
                                       changes=0, source="report")
        with self.lock:
            if data["action"] == "refresh" and not (self.thread and self.thread.is_alive()):
                self.failure = False
                self.thread = Thread(target=self.refresh, args=(links, projects, targets, connected), daemon=True)
                self.thread.start()
            running = bool(self.thread and self.thread.is_alive())
            rows = []
            active = self.checks.active if admin else None
            for key, project in projects.items():
                git = {"status": "disabled"}
                if key in targets:
                    git = self.remote.get((key, project["repository"], connected), {"status":"pending" if running else "unavailable"})
                local = None
                if key in links:
                    path, info = self.local.get(key, (None, None))
                    local = info if path == links[key] else {"pending":True}
                rows.append(dict(key=key, repository=project["repository"], available=project.get("available",True),
                                 github=git, local=local, checks=checks.get(key, {}),
                                 report=reports.get(key), active=active["mode"] if active and active["key"] == key else None))
            return dict(rows=rows, running=running, tools=admin and self.tools,
                        configured=bool(links), failed=self.failure or history_error)
