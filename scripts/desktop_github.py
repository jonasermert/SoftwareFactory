"""Per-profile GitHub catalog. Only the engine thread publishes completed scans."""
from datetime import datetime, timezone
import json
import os
import tempfile
from threading import Event, Thread

from scripts.github_api import Client, Device, Problem, Vault
from scripts.github_catalog import reconcile
from scripts.github_view import QUERY, parse_repository
from scripts.policy import ROOT


class DesktopGithub:
    def __init__(self, store):
        self.store = store
        self.summaries = {}
        self.path = store.state / "github-catalog.json"
        self.vault = Vault(store.state)
        self.device = None
        self.thread = None
        self.outcome = None
        self.progress = (0, 0)
        self.cancel = Event()
        self.started = False
        ids = json.loads((ROOT / "config/github_ids.json").read_text(encoding="utf-8"))
        self.data = {"mode": "off", "auto": False, "history": [], "cache": {}, "projects": {}}
        if self.path.is_file():
            try:
                saved = json.loads(self.path.read_text(encoding="utf-8"))
                if (saved["mode"] not in ("app", "cli", "off") or type(saved["auto"]) is not bool
                        or not isinstance(saved["cache"], dict) or not isinstance(saved["projects"], dict)
                        or not isinstance(saved["history"], list)
                        or not all(isinstance(item, dict) and "status" in item and "time" in item
                                   for item in saved["history"])
                        or not all(isinstance(p, dict) and type(p.get("id")) is int
                                   and {"type", "repository", "name"} <= p.keys()
                                   for p in saved["projects"].values())):
                    raise ValueError
                self.data.update(saved)
            except (TypeError, KeyError, ValueError, RecursionError):
                with tempfile.NamedTemporaryFile(dir=store.state, prefix="github-damaged-", delete=False) as copy:
                    copy.write(self.path.read_bytes())
                self.data["history"].append({"time": datetime.now(timezone.utc).isoformat(), "status": "damaged"})
        projects = self.data["projects"]
        for key, entry in store.projects.items():
            if key in ids and not any(p["id"] == ids[key] for p in projects.values()):
                projects.setdefault(key, dict(entry, id=ids[key]))
        self.apply()

    def apply(self):
        # Access and TaskBoard hold references to this dictionary.
        self.store.projects.update(self.data["projects"])

    def save(self, **changes):
        updated = {**self.data, **changes}
        with tempfile.TemporaryDirectory(dir=self.store.state) as tmp:
            path = os.path.join(tmp, "catalog.json")
            with open(path, "w", encoding="utf-8") as file:
                json.dump(updated, file)
            os.replace(path, self.path)
        self.data = updated

    def client(self):
        if self.data["mode"] == "cli":
            return Client()
        if self.data["mode"] == "app":
            token = self.vault.token("read")
            if token:
                return Client(token)
        raise Problem("login")

    def start(self):
        if self.thread:
            return
        self.started = True
        self.progress = (0, 0)
        self.cancel.clear()

        def report(index, total):
            if self.cancel.is_set():
                raise Problem("cancelled")
            self.progress = (index, total)

        def scan():
            try:
                self.outcome = reconcile(self.client(), self.data["projects"], self.data["cache"], report)
            except Problem as exc:
                self.outcome = str(exc)
            except Exception:
                self.outcome = "incomplete"

        self.thread = Thread(target=scan, daemon=True)
        self.thread.start()

    def collect(self):
        if not self.thread or self.thread.is_alive():
            return
        self.thread = None
        outcome = "cancelled" if self.cancel.is_set() else self.outcome
        self.outcome = None
        entry = {"time": datetime.now(timezone.utc).isoformat(timespec="seconds")}
        changes = {}
        if isinstance(outcome, tuple):
            projects, cache, counts = outcome
            changes.update(projects=projects, cache=cache)
            entry.update(status="ok", **counts)
        else:
            entry.update(status=outcome or "incomplete")
        try:
            self.save(history=[entry, *self.data["history"][:19]], **changes)
        except OSError:
            self.data["history"] = [{"time": entry["time"], "status": "storage"}, *self.data["history"][:19]]
            return
        self.apply()

    def on_login(self):
        if not self.started and self.data["auto"] and self.data["mode"] != "off":
            self.start()

    def summary(self, key):
        p = self.data["projects"].get(key)
        if not p or not p.get("available", True):
            return {"status": "unavailable"}
        try:
            client = self.client()
            owner, name = p["repository"].split("/")
            graphql = {"query": QUERY.replace("nameWithOwner", "nameWithOwner isFork"),
                       "variables": {"owner": owner, "name": name}}
            raw = client.api("graphql", graphql)
            repo = raw["data"]["repository"]
            if repo["databaseId"] != p["id"] or repo["isFork"] is not False:
                raise Problem("missing")
            result = dict(parse_repository(p["repository"], raw), status="ok")
            self.summaries[key] = result
            return result
        except Exception:
            previous = self.summaries.get(key)
            if previous and previous["repository"] == p["repository"] and previous["repositoryId"] == p["id"]:
                return dict(previous, status="stale")
            return {"status": "unavailable"}

    def handle(self, payload, sid):
        self.collect()
        action = payload.get("action")
        if self.thread and action not in ("status", "cancel"):
            raise Problem("busy")
        if action == "begin":
            if self.data["mode"] != "off":
                raise Problem("busy")
            self.device = Device(payload["client"].strip())
            self.device.sid = sid
        elif action == "poll":
            if self.device is None or self.device.sid != sid:
                raise Problem("expired")
            try:
                token = self.device.poll()
            except Problem:
                self.device = None
                raise
            if token:
                self.device = None
                Client(token).verify()
                self.vault.token("save", token)
                self.save(mode="app", auto=True)
                self.start()
        elif action == "cli":
            Client().verify()
            if self.data["mode"] == "app":
                self.vault.token("delete")
            self.device = None
            self.save(mode="cli", auto=True)
            self.start()
        elif action == "auto" and type(payload.get("enabled")) is bool:
            self.save(auto=payload["enabled"])
        elif action == "sync":
            if self.data["mode"] == "off":
                raise Problem("login")
            self.start()
        elif action == "cancel":
            self.device = None
            self.cancel.set()
        elif action == "disconnect":
            if self.data["mode"] == "app":
                self.vault.token("delete")
            self.device = None
            self.save(mode="off", auto=False)
        elif action != "status":
            raise Problem("invalid")
        result = {k: self.data[k] for k in ("mode", "auto", "history")}
        result.update(running=self.thread is not None, current=self.progress[0], total=self.progress[1])
        if self.device and self.device.sid == sid:
            result.update(code=self.device.code, interval=self.device.interval)
        return result
