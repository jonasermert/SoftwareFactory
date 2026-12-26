"""Defensive local matching of Pub lockfiles against the OSV Pub export."""
from datetime import datetime, timezone
from io import BytesIO
import json
import os
from pathlib import Path
import re
import tempfile
from threading import Lock, Thread
import time
from urllib.request import build_opener
from zipfile import ZipFile

import yaml

from scripts.access import Denied
from scripts.dependencies import direct, manifest, newer, NAME
from scripts.desktop_checkouts import identify
from scripts.github_api import NoRedirect, Problem

URL = "https://osv-vulnerabilities.storage.googleapis.com/Pub/all.zip"
TTL = 86400
LIMIT = 16 * 1024 * 1024
LEVELS = ("CRITICAL", "HIGH", "MODERATE", "LOW", "UNKNOWN")


def download():
    with build_opener(NoRedirect).open(URL, timeout=8) as response:
        return response.read(LIMIT + 1)


def decode(raw):
    if len(raw) > LIMIT:
        raise ValueError("archive")
    index = {}
    with ZipFile(BytesIO(raw)) as archive:
        if sum(f.file_size for f in archive.infolist()) > LIMIT * 4:
            raise ValueError("size")
        for entry in archive.infolist():
            if not entry.filename.endswith(".json"):
                continue
            doc = json.loads(archive.read(entry))
            if doc.get("withdrawn"):
                continue
            if not re.fullmatch(r"[a-zA-Z0-9._-]{1,128}", doc["id"]):
                raise ValueError("id")
            severity = str((doc.get("database_specific") or {}).get("severity", "")).upper()
            if severity == "MEDIUM":
                severity = "MODERATE"
            for item in doc["affected"]:
                package = item.get("package", {})
                if package.get("ecosystem") != "Pub":
                    continue
                info = dict(id=doc["id"], summary=str(doc.get("summary") or doc["id"])[:280],
                            severity=severity if severity in LEVELS else "UNKNOWN",
                            cves=[v for v in doc.get("aliases", []) if re.fullmatch(r"CVE-\d{4}-\d{4,}", v)])
                index.setdefault(package["name"], []).append((info, item))
    if not index:
        raise ValueError("empty")
    return index


def match(version, item):
    hit = version in item.get("versions", [])
    unknown = False
    fixes = []
    for span in item.get("ranges", []):
        if span.get("type") not in ("SEMVER", "ECOSYSTEM"):
            unknown = True
            continue
        active = False
        for event in span["events"]:
            if "introduced" in event:
                start = event["introduced"]
                active = start == "0" or not newer(start, version)
            elif "fixed" in event or "last_affected" in event or "limit" in event:
                end = event.get("fixed") or event.get("limit") or event.get("last_affected")
                inside = not newer(version, end) if "last_affected" in event else newer(end, version)
                if active and inside:
                    hit = True
                    if "fixed" in event:
                        fixes.append(end)
                active = False
            else:
                unknown = True
        hit |= active
    if not hit and (unknown or not (item.get("versions") or item.get("ranges"))):
        raise Problem("unsupported")
    return hit, fixes


def inspect_packages(packages, index):
    if not isinstance(packages, dict) or not packages:
        raise Problem("manifest")
    hits = {}
    checked = skipped = 0
    for name, pkg in packages.items():
        if not isinstance(pkg, dict) or not isinstance(name, str) or not NAME.fullmatch(name):
            raise Problem("manifest")
        desc = pkg.get("description")
        if (pkg.get("source") != "hosted" or not isinstance(desc, dict)
                or desc.get("url", "").rstrip("/") not in ("https://pub.dev", "https://pub.dartlang.org")
                or desc.get("name") != name):
            skipped += 1
            continue
        version = pkg["version"]
        if not isinstance(version, str) or not re.fullmatch(r"\d+\.\d+\.\d+(?:[-+][\w.+-]+)?", version):
            raise Problem("manifest")
        checked += 1
        for info, item in index.get(name, []):
            affected, fixed = match(version, item)
            if affected:
                hits[name, info["id"]] = dict(info, name=name, version=version, fixed=fixed,
                                                direct=pkg.get("dependency") in ("direct main", "direct dev"))
    return dict(checked=checked, skipped=skipped,
                findings=sorted(hits.values(), key=lambda h: (LEVELS.index(h["severity"]), h["name"], h["id"])))


def guard(before, after, name, index):
    def read(raw):
        doc = yaml.safe_load(raw)
        result = inspect_packages(doc["packages"], index)
        return {(v["name"], v["id"]) for v in result["findings"]}, doc["packages"]
    old, _ = read(before)
    hits, packages = read(after)
    if not any(n == name for n, _ in old):
        raise Problem("securityChanged")
    if any(n == name for n, _ in hits) or hits - old:
        raise Problem("securityBlocked")
    for n, _ in old:
        if n in packages and not inspect_packages({n: packages[n]}, index)["checked"]:
            raise Problem("securityBlocked")


class SecurityCenter:
    def __init__(self, host):
        self.host = host
        self.cache = host.store.state / "osv-pub.zip"
        self.lock = Lock()
        self.thread = None
        self.index = {}
        self.fetched = 0
        self.last = 0
        self.result = {"rows": [], "status": "idle"}
        self.warnings = []

    def start(self):
        def watch():
            stop = self.host.monitor.stop
            while not stop.is_set():
                self.request()
                stop.wait(60)
        Thread(target=watch, daemon=True).start()

    def verify(self, before, after, name):
        guard(before, after, name, self.fresh_index())

    def request(self, force=False, rescan=False):
        with self.lock:
            if self.thread and self.thread.is_alive():
                return
            if not force and not rescan and time.monotonic() - self.last < 600 and self.last:
                return
            self.thread = Thread(target=self.scan, args=(force,), daemon=True)
            self.thread.start()

    def handle(self, data, user):
        if user["role"] != "admin":
            raise Denied()
        if data["action"] != "securityStatus":
            self.request(data["action"] == "securityRefresh", rescan=True)
        with self.lock:
            return dict(self.result, running=bool(self.thread and self.thread.is_alive()),
                        tools=self.host.tools)

    def fresh_index(self):
        with self.lock:
            if not self.index or not 0 <= time.time()-self.fetched < TTL:
                raise Problem("securityStale")
            return self.index

    def feed(self, force):
        try:
            if not self.index and self.cache.stat().st_size <= LIMIT and not self.cache.is_symlink():
                index = decode(self.cache.read_bytes())
                with self.lock:
                    self.index, self.fetched = index, self.cache.stat().st_mtime
        except Exception:
            pass
        if not force and self.index and 0 <= time.time()-self.fetched < TTL:
            return "current"
        try:
            raw = download()
            parsed = decode(raw)
            with tempfile.NamedTemporaryFile(dir=self.cache.parent, delete=False) as out:
                out.write(raw)
            try:
                os.replace(out.name, self.cache)
            finally:
                Path(out.name).unlink(missing_ok=True)
            with self.lock:
                self.index, self.fetched = parsed, time.time()
            return "current"
        except Exception:
            return "cached" if self.index else "unavailable"

    def scan(self, force=False):
        rows, warnings = [], []
        status = "unavailable"
        try:
            links = self.host.links.links()
            status = self.feed(force) if links else "empty"
            for key, path in sorted(links.items()):
                if key not in self.host.store.projects:
                    continue
                row = dict(key=key, repository=self.host.store.projects[key]["repository"], findings=[])
                rows.append(row)
                try:
                    actual, folder = identify(Path(path), self.host.store.projects)
                    if actual != key:
                        raise Problem("origin")
                    packages = manifest(folder / "pubspec.lock")["packages"]
                    if not self.index:
                        row["error"] = "feed"
                        continue
                    eligible = direct(folder)
                    result = inspect_packages(packages, self.index)
                    row.update(result, directory=str(folder))
                    for f in row["findings"]:
                        f["upgradable"] = f["direct"] and f["name"] in eligible
                        warnings.append(dict(id=f'{key}/{f["name"]}/{f["version"]}/{f["id"]}',
                            key=key, package=f["name"], advisory=f["id"], severity=f["severity"]))
                except Exception:
                    row["error"] = "lock"
        except Exception:
            status = "unavailable"
        finally:
            with self.lock:
                self.last = time.monotonic()
                self.warnings = sorted(warnings, key=lambda x: LEVELS.index(x["severity"]))[:50]
                self.result = dict(rows=rows, status=status,
                    scanned=datetime.now(timezone.utc).isoformat(timespec="seconds"),
                    fetched=datetime.fromtimestamp(self.fetched, timezone.utc).isoformat(timespec="seconds")
                    if self.fetched else None, stale=not 0 <= time.time()-self.fetched < TTL)
