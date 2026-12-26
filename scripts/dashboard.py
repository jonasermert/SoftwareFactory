"""Loopback HTTP API. Optional tools are restricted to operator-approved worktrees."""
from scripts.first_run import guide
import argparse
from scripts import project_terminal, pairing, operations, ops_core, approvals, board_views, issue_links, work_orders
from http.cookies import SimpleCookie, CookieError
from scripts.access import Access, Denied, audit, LIFETIME
from scripts.analytics import analyze, export_csv
from scripts.github_view import GithubView
from scripts.project_overview import Overview
from scripts.github_api import Problem
from scripts.history import reports
from scripts.pilot import panel
from scripts.retrieval import search
from scripts.tasks import Conflict, TaskBoard
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import hashlib
import json
from threading import Lock
import mimetypes
import os
from pathlib import Path
import sqlite3
import shutil
from urllib.parse import unquote, urlsplit

import yaml
from scripts.policy import ROOT
from scripts.projects import registry
from scripts.service_status import ServiceStatus

WEB = ROOT / "apps/factory_dashboard/build/web"


class Store:
    def __init__(self, state, runs):
        state.mkdir(exist_ok=True, parents=True)
        self.state = state
        self.shared = {k.strip() for k in os.environ.get("FACTORY_KNOWLEDGE", "").split(",")}
        self.db = state / "board.sqlite3"
        self.runs = runs
        self._lock = Lock()
        self._signature = None
        self._runs = []
        self.projects = registry()
        enabled = {k.strip() for k in os.environ.get("FACTORY_GITHUB", "").split(",")}
        self.github = GithubView(self.projects, enabled)
        self.agents = []
        default = yaml.safe_load((ROOT / "factory/factory.yaml").read_text())["workerDefaults"]["runner"]
        for path in sorted(ROOT.glob("factory/workers/*/worker.md")):
            header = yaml.safe_load(path.read_text().split("---\n", 2)[1])
            self.agents.append({"name": path.parent.name, "role": header["workerRole"],
                                "runner": header.get("runner", default), "description": header["description"]})
        self.access = Access(self.db, self.projects)
        self.board = TaskBoard(self.db, self.projects, {agent["name"] for agent in self.agents})
        with self.access.transaction() as db:
            ops_core.recover(db)
        self.overview = None
        self.service_status = ServiceStatus(self)
        self.terminal = project_terminal.Terminal(self)

    def recent_runs(self):
        # A renamed or atomically replaced report must invalidate the cache too.
        with self._lock:
            signature = []
            for path in self.runs.glob("*.json"):
                try:
                    stat = path.lstat()
                except OSError:
                    continue
                signature.append((path.name, stat.st_ino, stat.st_size,
                                  stat.st_mtime_ns, stat.st_ctime_ns))
            signature.sort()
            if signature != self._signature:
                self._runs = reports(self.runs)
                self._signature = signature
            return self._runs

    def snapshot(self):
        return {**self.board.snapshot(), "agents": self.agents, "runs": self.recent_runs(),
                "projects": [{"key": k, "type": p["type"], "repository": p["repository"],
                              "name": p["name"], "directory": p.get("directory", "."),
                              **{field: p[field] for field in ("available", "private", "archived") if field in p}}
                             for k, p in self.projects.items()]}

    def change(self, data):
        return self.board.change(data)


def handler(store, web, port):
    if store.overview is None:
        store.overview = Overview(store)
    store.service_status.port = port
    allowed = {f"127.0.0.1:{port}", f"localhost:{port}"}

    class Handler(BaseHTTPRequestHandler):
        def identity(self, db):
            jar = SimpleCookie()
            try:
                jar.load(self.headers.get("Cookie", ""))
            except CookieError:
                raise Denied(401, "login")
            key = f"factory_{port}"
            token = jar[key].value if key in jar else ""
            return store.access.current(db, token, self.headers.get("X-Factory-Session"))

        def cookie(self, value):
            seconds = LIFETIME if value else 0
            return f"factory_{port}={value}; Path=/api; HttpOnly; SameSite=Strict; Max-Age={seconds}"

        def snapshot_response(self):
            try:
                with store.access.transaction() as db:
                    user = self.identity(db)
                    views = board_views.personal(db, user, store.projects)
                snapshot = store.snapshot()
                snapshot["views"] = views
                if user["role"] != "admin":
                    keys = set(user["projects"]).intersection(store.projects)
                    snapshot["projects"] = [p for p in snapshot["projects"] if p["key"] in keys]
                    for kind in ("tasks", "runs", "milestones"):
                        snapshot[kind] = [r for r in snapshot[kind] if r["project"] in keys]
                snapshot["user"] = user
                if user["role"] == "admin":
                    snapshot["firstRun"] = guide(snapshot["tasks"])
                    snapshot["monitorAlerts"] = store.overview.monitor.alerts()
                    snapshot["securityAlerts"] = store.overview.security.warnings
                payload = json.dumps(snapshot, sort_keys=True, separators=(",", ":")).encode()
            except Denied as exc:
                if exc.status == 401 and exc.reason in ("login", "setup"):
                    return self.reply({"error": exc.reason, "localTools": bool(store.overview.tools)}, status=401)
                return self.reply({"error": exc.reason}, status=exc.status)
            except (OSError, sqlite3.Error):
                return self.reply({"error": "temporarily unavailable"}, status=503)
            tag = '"' + hashlib.sha256(payload).hexdigest() + '"'
            tags = [value.strip() for value in self.headers.get("If-None-Match", "").split(",")]
            if self.command == "GET" and tag in tags:
                self.send_response(304)
                self.send_header("ETag", tag)
                self.send_header("Cache-Control", "private, no-store")
                self.end_headers()
                return
            return self.reply(payload, tag=tag)

        def reply(self, body, mime="application/json", status=200, tag=None, cookie=None):
            if not isinstance(body, bytes):
                body = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", mime)
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("X-Frame-Options", "DENY")
            if cookie:
                self.send_header("Set-Cookie", cookie)
            if tag:
                self.send_header("ETag", tag)
            self.send_header("Cache-Control", "private, no-store" if tag else "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.headers.get("Host") not in allowed:
                return self.send_error(403)
            route = unquote(urlsplit(self.path).path)
            if route.startswith("/api/release-build/"):
                try:
                    with store.access.transaction() as db:
                        user = self.identity(db)
                    file = store.overview.releases.artifact(route.split("/")[-1], user)
                    with file.open("rb") as stream:
                        self.send_response(200)
                        self.send_header("Content-Type","application/octet-stream")
                        self.send_header("Content-Disposition", f'attachment; filename="{file.name}"')
                        self.send_header("Content-Length", str(file.stat().st_size))
                        self.send_header("Cache-Control", "private, no-store")
                        self.end_headers()
                        shutil.copyfileobj(stream, self.wfile)
                    return
                except (Denied, Problem, OSError, ValueError, sqlite3.Error):
                    return self.send_error(403)
            if route == "/status":
                route = "/index.html"
            if route == "/api/status":
                return self.reply(store.service_status.read())
            if route == "/api/health":
                return self.reply({"status": "ok"})
            if route == "/api/snapshot":
                return self.snapshot_response()
            path = (web / (route.lstrip("/") or "index.html")).resolve()
            if not path.is_relative_to(web.resolve()) or not path.is_file():
                return self.send_error(404)
            return self.reply(path.read_bytes(), mimetypes.guess_type(path)[0] or "application/octet-stream")

        def do_POST(self):
            host = self.headers.get("Host")
            if host not in allowed or self.headers.get("Origin") != "http://" + host:
                return self.send_error(403)
            if self.path not in ("/api/node", "/api/tasks", "/api/github", "/api/analytics", "/api/login", "/api/account", "/api/knowledge", "/api/pilots", "/api/overview", "/api/checks", "/api/monitor"):
                return self.send_error(404)
            if self.headers.get_content_type() != "application/json":
                return self.send_error(415)
            try:
                size = int(self.headers.get("Content-Length", 0))
                if not 0 < size <= 65536:
                    return self.send_error(413)
                data = json.loads(self.rfile.read(size))
                if not isinstance(data, dict):
                    raise ValueError()
                if self.path == "/api/node":
                    return self.reply(pairing.endpoint(store,data))
                if self.path == "/api/login":
                    token, sid = store.access.login(data)
                    return self.reply({"sid": sid}, cookie=self.cookie(token))
                with store.access.transaction() as db:
                    user = self.identity(db)
                    if self.path == "/api/tasks" and data.get("action") in board_views.ACTIONS:
                        board_views.change(db, user, store.projects, data)
                    if self.path == "/api/pilots":
                        result = panel(db, user, data, store.projects)
                    else:
                        result = store.access.account(db, user, data) if self.path == "/api/account" else None
                if self.path == "/api/tasks" and data.get("action") in board_views.ACTIONS:
                    return self.snapshot_response()
                if result is not None:
                    if self.path == "/api/account" and data.get("action") in ("logout","revoke","password","update"):
                        store.terminal.sweep()
                    return self.reply(result, cookie=self.cookie("") if result.get("signedOut") else None)
                keys = None if user["role"] == "admin" else set(user["projects"]).intersection(store.projects)
                key = data.get("project")
                if key is not None and not isinstance(key, str):
                    raise ValueError()
                if key is not None and keys is not None and key not in keys:
                    raise Denied()
                if self.path == "/api/overview" and data.get("action") == "cli":
                    return self.reply(store.terminal.handle(data, user))
                if self.path == "/api/overview" and data.get("action") == "operations":
                    return self.reply(operations.handle(store, data, self.identity, user))
                if self.path == "/api/overview" and data.get("action") in ("approvals", "decide"):
                    return self.reply(approvals.handle(store, user, data, self.identity))
                if self.path == "/api/overview" and data.get("action") in work_orders.ACTIONS:
                    return self.reply(work_orders.handle(store, user, data, self.identity))
                if self.path in ("/api/overview", "/api/checks", "/api/monitor"):
                    try:
                        if self.path == "/api/monitor":
                            return self.reply(store.overview.monitor.handle(data, user))
                        action = store.overview.handle if self.path == "/api/overview" else store.overview.execute
                        return self.reply(action(data, user))
                    except Problem as exc:
                        return self.reply({"error": str(exc)})
                    except (KeyError, TypeError, OSError):
                        return self.send_error(400)
                if self.path == "/api/knowledge":
                    if set(data) != {"project", "query", "mode"} or key not in store.projects:
                        raise ValueError()
                    if key not in store.shared:
                        return self.reply({"status": "disabled", "hits": []})
                    return self.reply(search(store.state, key, data["query"], data["mode"]))
                if self.path == "/api/analytics":
                    if not isinstance(data, dict) or set(data) != {"unit", "project"}:
                        return self.send_error(400)
                    report = analyze(store.runs, data["unit"], data["project"], allowed=keys, catalog=store.projects)
                    return self.reply({"report": report, "csv": export_csv(report)})
                if self.path == "/api/github":
                    return self.reply(issue_links.handle(store, user, data, self.identity))
                def authorize(db, project):
                    actor = self.identity(db)
                    if actor["sid"] != user["sid"] or actor["role"] == "viewer":
                        raise Denied()
                    if actor["role"] != "admin" and project not in actor["projects"]:
                        raise Denied()
                    if actor["role"] == "developer" and ("archived" in data or
                            isinstance(data.get("patch"), dict) and "archived" in data["patch"]):
                        raise Denied()

                def record(db, task, kind):
                    audit(db, user["name"], "task." + kind, str(task))

                store.board.change(data, authorize, record)
            except Denied as exc:
                return self.reply({"error": exc.reason}, status=exc.status)
            except sqlite3.Error:
                return self.reply({"error": "temporarily unavailable"}, status=503)
            except (Conflict, board_views.ViewConflict):
                return self.reply({"error": "stale"}, status=409)
            except (ValueError, RecursionError, OverflowError):
                return self.send_error(400)
            return self.snapshot_response()

    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--container", action="store_true", help="Only with loopback port mapping")
    args = parser.parse_args()
    state = Path(os.environ.get("FACTORY_STATE", ROOT / ".factory"))
    runs = Path(os.environ.get("FACTORY_RUNS", state / "runs"))
    store = Store(state, runs)
    bind = "0.0.0.0" if args.container else "127.0.0.1"
    with ThreadingHTTPServer((bind, args.port), handler(store, WEB, args.port)) as server:
        store.service_status.start()
        store.overview.security.start()
        print(f"Dashboard http://127.0.0.1:{args.port}", flush=True)
        try:
            server.serve_forever()
        finally:
            store.terminal.close()
            store.overview.releases.close()
            store.overview.dependencies.close()
            store.overview.monitor.close()


if __name__ == "__main__":
    main()
