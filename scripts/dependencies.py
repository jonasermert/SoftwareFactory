"""One reviewed lockfile upgrade at a time, rehearsed outside the checkout."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from threading import Event, Thread
import time
from uuid import uuid4

import yaml

from scripts import desktop_checks, repairs
from scripts.access import Denied
from scripts.desktop_checkouts import git, inspect, identify
from scripts.github_api import Problem

NAME = re.compile(r"[a-zA-Z_][a-zA-Z_0-9]{0,127}")


def newer(candidate, installed):
    """Compare release numbers, prerelease identifiers and Pub build suffixes."""
    def parts(value):
        return tuple((0, int(x)) if x.isdigit() else (1, x) for x in value.split(".")) if value else ()

    def order(version):
        release, _, build = version.partition("+")
        core, _, pre = release.partition("-")
        if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", core):
            raise Problem("unsupported")
        return parts(core), not pre, parts(pre), parts(build)
    return order(candidate) > order(installed)


def manifest(file):
    if not file.is_file() or file.is_symlink() or file.stat().st_size > 262144:
        raise Problem("manifest")
    try:
        data = yaml.safe_load(file.read_bytes())
        if not isinstance(data, dict):
            raise Problem("manifest")
        return data
    except (ValueError, RecursionError, yaml.YAMLError):
        raise Problem("manifest") from None


def versions(file):
    packages = manifest(file).get("packages")
    if not isinstance(packages, dict):
        raise Problem("manifest")
    return {name: str(p["version"]) for name, p in packages.items()
            if isinstance(name, str) and NAME.fullmatch(name) and isinstance(p, dict)
            and isinstance(p.get("version"), str)}


def direct(folder):
    spec = manifest(folder / "pubspec.yaml")
    result = {}
    for kind in ("dependencies", "dev_dependencies"):
        for name, constraint in (spec.get(kind) or {}).items():
            if NAME.fullmatch(name) and isinstance(constraint, (str, type(None))):
                result[name] = dict(constraint=constraint or "any", dev=kind=="dev_dependencies")
    return result


def catalog(host):
    links = host.links.links()
    latest = {}
    for row in host.monitor.summaries(links):
        if row["mode"] == "outdated" and row["status"] == "passed":
            latest.setdefault(row["key"], row)
    projects = []
    for key, path in sorted(links.items()):
        if key not in host.store.projects:
            continue
        item = dict(key=key, repository=host.store.projects[key]["repository"], packages=[])
        projects.append(item)
        try:
            actual, folder = identify(Path(path), host.store.projects)
            if actual != key:
                raise Problem("changed")
            lock = folder / "pubspec.lock"
            current = versions(lock) if lock.exists() else {}
            cached = latest.get(key, {})
            updates = {p["name"]:p for p in cached.get("packages", [])}
            item.update(directory=str(folder), checked=cached.get("started"))
            for name, info in sorted(direct(folder).items()):
                version = current.get(name)
                update = updates.get(name, {})
                item["packages"].append(dict(info, name=name, current=version,
                    latest=update.get("latest") if version == update.get("current") else None,
                    resolvable=update.get("resolvable") if version == update.get("current") else None))
        except (Problem, OSError, TypeError, ValueError, AttributeError, KeyError):
            item["error"] = "manifest"
    return dict(projects=projects, tools=host.tools)


def verified(host, key, directory, name):
    link = host.links.links().get(key)
    if not link:
        raise Problem("missing")
    row = inspect(Path(link), host.store.projects, key)
    if row["directory"] != directory or row["changes"] or row["commit"] == "(initial)":
        raise Problem("changed")
    folder = Path(directory)
    if name not in direct(folder) or (folder / "pubspec_overrides.yaml").exists():
        raise Problem("unsupported")
    lock = folder / "pubspec.lock"
    if name not in versions(lock):
        raise Problem("manifest")
    return row, repairs.read(lock)[0]


def stage(folder, dest):
    files = git(folder, "ls-files", "-z", "--", ".").split("\0")
    size = 0
    for name in filter(None, files):
        path = folder / name
        if not path.is_file() or path.resolve() != path or not path.is_relative_to(folder) or ".." in Path(name).parts:
            raise Problem("unsupported")
        size += path.stat().st_size
        if size > 512*1024*1024:
            raise Problem("size")
        target = dest / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path, target)


def run_command(mode, folder, cancel):
    process, stop = desktop_checks.spawn(mode, str(folder))
    deadline = time.monotonic() + 1800
    try:
        while True:
            if cancel.is_set():
                raise Problem("cancelled")
            if time.monotonic() >= deadline:
                raise Problem("timeout")
            try:
                process.communicate(timeout=0.5)
                return process.returncode == 0
            except subprocess.TimeoutExpired:
                continue
    finally:
        stop()
        process.wait(timeout=5)


class Manager:
    def __init__(self, host):
        self.host = host
        self.job = {}
        self.candidate = None
        self.cancel = Event()
        self.thread = None

    def close(self):
        self.cancel.set()
        if self.thread:
            self.thread.join(3)

    def handle(self, data, user):
        if user["role"] != "admin":
            raise Denied()
        action = data["action"]
        if action == "packages":
            return catalog(self.host)
        if not self.host.tools:
            raise Denied()
        with self.host.command:
            if action == "preparePackage":
                key, name = data.get("key"), data.get("package")
                if not isinstance(key, str) or not isinstance(name, str) or not NAME.fullmatch(name):
                    raise Problem("invalid")
                if self.host.checks.active or (self.thread and self.thread.is_alive()):
                    raise Problem("busy")
                row, before = verified(self.host, key, data.get("directory"), name)
                self.security_update = data.get("security") is True
                if self.security_update:
                    self.host.security.fresh_index()
                self.owner = user["sid"]
                self.job = dict(id=uuid4().hex, key=key, package=name, state="copy", changes=[])
                self.candidate = None
                self.cancel.clear()
                self.thread = Thread(target=self.prepare, args=(row, before, data.get("offline") is True), daemon=True)
                self.thread.start()
            elif not self.job or self.owner != user["sid"] or self.job["id"] != data.get("id"):
                raise Problem("invalid")
            elif action == "cancelPackage" and self.job["state"] not in ("sync", "applied", "syncFailed"):
                self.cancel.set()
                self.candidate = None
                self.job = dict(self.job, state="cancelled")
            elif action == "applyPackage":
                if self.host.checks.active:
                    raise Problem("busy")
                if not self.candidate or self.job["state"] != "ready":
                    raise Problem("invalid")
                row, before, after, expiry = self.candidate
                current, raw = verified(self.host, row["key"], row["directory"], self.job["package"])
                if current != row or raw != before or time.monotonic() > expiry:
                    raise Problem("changed")
                if self.security_update:
                    self.host.security.verify(before, after, self.job["package"])
                repairs.replace(Path(row["directory"]) / "pubspec.lock", before, after)
                self.candidate = None
                self.job = dict(self.job, state="sync")
                self.host.checks.syncing = True
                self.thread = Thread(target=self.sync, args=(Path(row["directory"]),), daemon=True)
                self.thread.start()
            elif action != "packageStatus":
                raise Problem("invalid")
            return dict(self.job)

    def sync(self, folder):
        state = "syncFailed"
        try:
            if run_command("syncLock", folder, self.cancel):
                state = "applied"
        except (OSError, Problem, subprocess.SubprocessError):
            pass
        finally:
            self.host.checks.syncing = False
            self.job = dict(self.job, state=state)
            if self.security_update:
                self.host.security.request(rescan=True)

    def prepare(self, row, before, offline):
        folder = Path(row["directory"])
        name = self.job["package"]
        try:
            with tempfile.TemporaryDirectory(prefix="factory-pub-") as tmp:
                dest = Path(tmp).resolve()
                stage(folder, dest)
                lock = dest / "pubspec.lock"
                lock.write_bytes(before)
                old = versions(lock)
                for mode in ("upgrade:" + ("offline:" if offline else "") + name, "analyze", "test"):
                    if self.cancel.is_set():
                        raise Problem("cancelled")
                    step = mode.split(":")[0]
                    self.job = dict(self.job, state=step)
                    if not run_command(mode, dest, self.cancel):
                        raise Problem(step+"Failed")
                    if step == "upgrade":
                        new = versions(lock)
                        after = repairs.read(lock)[0]
                        if name not in new:
                            raise Problem("invalid")
                        if not newer(new[name], old[name]):
                            raise Problem("unchanged")
                        if self.security_update:
                            self.host.security.verify(before, after, name)
                        changes = [dict(name=k, before=old.get(k), after=new.get(k))
                                   for k in sorted(set(old)|set(new)) if old.get(k)!=new.get(k)]
                        self.job = dict(self.job, changes=changes)
                if lock.is_symlink() or lock.read_bytes()!=after:
                    raise Problem("changed")
            with self.host.command:
                if not self.cancel.is_set():
                    self.candidate = (row, before, after, time.monotonic()+900)
                    self.job = dict(self.job, state="ready")
        except Exception as exc:
            self.job = dict(self.job, state=str(exc) if isinstance(exc, Problem) else "unavailable")
