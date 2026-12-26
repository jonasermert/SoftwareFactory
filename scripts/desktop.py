"""Private desktop adapter. One JSON request per line on the parent process pipes."""
from email.message import Message
from io import BytesIO
import json
import os
import sqlite3
from pathlib import Path
import sys

from scripts import repairs
from scripts.dashboard import Store, handler
from scripts.access import Denied
from scripts.desktop_storage import before_migration, daily, manage
from scripts.desktop_github import DesktopGithub
from scripts.desktop_updates import Updates
from scripts.desktop_checkouts import Checkouts
from scripts.desktop_checks import Checks, worker
from scripts.project_overview import Overview
from scripts.github_api import Problem


def session(store):
    catalog = DesktopGithub(store)
    updates = Updates()
    checkouts = Checkouts(store)
    checks = Checks(checkouts)
    store.overview = Overview(store, checkouts, checks, catalog)
    # Reuse the web authorization, validation and transaction boundaries without
    # binding a TCP socket. Session credentials stay inside this child process.
    class Desktop(handler(store, None, 0)):
        def __init__(self):
            self.session_cookie = ""

        def close(self):
            store.terminal.close()
            store.overview.releases.close()
            store.overview.dependencies.close()
            store.overview.monitor.close()

        def reply(self, body, mime=None, status=200, tag=None, cookie=None):
            if cookie is not None:
                self.session_cookie = cookie.split(";", 1)[0]
            if isinstance(body, bytes):
                body = json.loads(body)
            return {"status": status, "body": body}

        def send_error(self, code, *args):
            return self.reply({"error": "invalid"}, status=code)

        def dispatch(self, route, body):
            catalog.collect()
            if route == "setup":
                try:
                    data = json.loads(body)
                    if data.get("name") != "admin":
                        raise ValueError()
                    store.access.bootstrap("admin", data["password"])
                except (KeyError, ValueError, AttributeError):
                    return self.send_error(400)
                route = "login"
            self.headers = Message()
            self.headers["Cookie"] = self.session_cookie
            self.headers["Host"] = "127.0.0.1:0"
            self.headers["Origin"] = "http://127.0.0.1:0"
            self.path = "/api/" + route
            if route in ("catalog", "updates", "checkouts", "checks"):
                try:
                    with store.access.transaction() as db:
                        user = self.identity(db)
                    if user["role"] != "admin":
                        if route in ("catalog", "updates", "checkouts", "checks"):
                            raise Denied()
                        return self.reply({"status": "disabled"})
                    if route == "checks":
                        payload = json.loads(body)
                        if payload.get("action") in ("source", "task", "rerun", *repairs.ACTIONS):
                            return self.reply(store.overview.execute(payload, user))
                        with store.overview.command:
                            result = checks.handle(payload)
                            if payload.get("action") == "status":
                                result["undo"] = repairs.undo_info(store.overview, payload["key"])
                            return self.reply(result)
                    if route == "checkouts":
                        payload = json.loads(body)
                        if payload.get("action") in ("link", "unlink") and checks.active:
                            raise Problem("checking")
                        return self.reply(checkouts.handle(payload, user["sid"]))
                    if route == "updates":
                        request=json.loads(body)
                        if request.get("action") in ("check","status"):
                            with store.access.transaction() as db:
                                active=checks.active or any(
                                    json.loads(row[0]).get("state") in ("running","cancelling")
                                    for row in db.execute("SELECT body FROM operations WHERE kind='run'"))
                            if active:
                                return self.reply({"status":"deferred"})
                        return self.reply(updates.handle(request, user, catalog))
                    return self.reply(catalog.handle(json.loads(body), user["sid"]))
                except Denied as exc:
                    return self.reply({"error": exc.reason}, status=exc.status)
                except Problem as exc:
                    return self.reply({"error": str(exc)})
                except (KeyError, TypeError, ValueError, OSError):
                    return self.reply({"error": "incomplete"})
            if route == "storage":
                try:
                    with store.access.transaction() as db:
                        user = self.identity(db)
                        result = manage(store, db, user, json.loads(body))
                    if result.get("signedOut"):
                        self.session_cookie = ""
                    return self.reply(result)
                except Denied as exc:
                    return self.reply({"error": exc.reason}, status=exc.status)
                except (KeyError, TypeError, ValueError, OSError, sqlite3.Error):
                    return self.send_error(400)
            if route == "status":
                return self.reply(store.service_status.read())
            if route == "snapshot":
                self.command = "GET"
                result = self.snapshot_response()
                if result["status"] == 200:
                    daily(store)
                    if result["body"]["user"]["role"] == "admin":
                        catalog.on_login()
                return result
            self.command = "POST"
            encoded = body.encode("utf-8")
            self.headers["Content-Type"] = "application/json"
            self.headers["Content-Length"] = str(len(encoded))
            self.rfile = BytesIO(encoded)
            return self.do_POST()

    return Desktop()


def main():
    state = Path(os.environ["FACTORY_STATE"])
    before_migration(state)
    store = Store(state, state / "runs")
    client = session(store)
    store.service_status.start()
    store.overview.security.start()
    try:
        for line in sys.stdin.buffer:
            try:
                request = json.loads(line)
                response = client.dispatch(request["path"], request["body"])
            except Exception:
                # Never include a password, request payload or traceback in the protocol.
                response = {"status": 500, "body": {"error": "unavailable"}}
            print(json.dumps(response, ensure_ascii=True, separators=(",", ":")), flush=True)
    finally:
        client.close()


if __name__ == "__main__":
    if sys.argv[1:] == ["--flutter-worker"]:
        sys.exit(worker())
    main()
