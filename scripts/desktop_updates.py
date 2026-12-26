"""Read-only, on-demand release checks for the Windows desktop engine."""
from datetime import datetime, timezone
import re
from threading import Thread

import yaml

from scripts.github_api import Problem
from scripts.policy import ROOT

ASSETS = {"SoftwareFactory-Setup-x64.exe", "SoftwareFactory-Windows-x64.zip", "SHA256SUMS.txt"}
NUM = r"(0|[1-9][0-9]{0,8})"
VERSION = re.compile(rf"{NUM}\.{NUM}\.{NUM}(?:-rc\.{NUM})?")


def version_key(value):
    match = VERSION.fullmatch(value)
    if not match:
        raise ValueError("Invalid Windows version")
    major, minor, patch, rc = match.groups()
    return int(major), int(minor), int(patch), rc is None, int(rc or 0)


def installed():
    path = ROOT / "apps/factory_windows/pubspec.yaml"
    value = yaml.safe_load(path.read_text(encoding="utf-8"))["version"].split("+")[0]
    version_key(value)
    return value


def check(client, current, previews):
    best = None
    local = version_key(current)
    for page in range(1, 11):
        items = client.api(f"repos/jonasermert/softwarefactory/releases?per_page=100&page={page}")
        if not isinstance(items, list) or len(items) > 100:
            raise Problem("incomplete")
        for item in items:
            tag = item.get("tag_name", "")
            if item.get("draft") is not False or not tag.startswith("windows-v"):
                continue
            version = tag.removeprefix("windows-v")
            if not VERSION.fullmatch(version):
                continue
            preview = "-rc." in version
            if item.get("prerelease") is not preview or (preview and not previews):
                continue
            files = {a["name"] for a in item["assets"]
                     if a.get("state") == "uploaded" and a.get("size", 0) > 0}
            if ASSETS <= files and (best is None or version_key(version) > version_key(best)):
                best = version
        if len(items) < 100:
            break
    else:
        raise Problem("incomplete")
    if best is None:
        return {"status": "empty"}
    return {"status": "available" if version_key(best) > local else "current", "latest": best}


class Updates:
    def __init__(self):
        self.thread = None
        self.result = {}
        self.owner = None

    def handle(self, payload, user, catalog):
        current = installed()
        response = {"installed": current, "status": "idle"}
        action = payload.get("action")
        if action == "version":
            return response
        if action not in ("check", "status"):
            raise ValueError()
        if self.thread and self.thread.is_alive():
            return dict(response, status="checking" if self.owner == user["sid"] else "busy")
        if action == "status":
            return {**response, **self.result} if self.owner == user["sid"] else response
        previews = payload.get("previews")
        if type(previews) is not bool:
            raise ValueError()
        self.owner = user["sid"]
        self.result = {}
        try:
            client = catalog.client()
        except Problem as exc:
            self.result = {"status": str(exc)}
            return {**response, **self.result}

        def run():
            try:
                result = check(client, current, previews)
            except Problem as exc:
                result = {"status": str(exc)}
            except Exception:
                result = {"status": "incomplete"}
            self.result = dict(result, checked=datetime.now(timezone.utc).isoformat(timespec="seconds"))

        self.thread = Thread(target=run, daemon=True)
        self.thread.start()
        return dict(response, status="checking")
