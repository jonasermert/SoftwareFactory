"""Shared, data-only acceptance report contract for web and desktop."""
from datetime import datetime
import json
import math
import os
import re
import subprocess
import sqlite3

from scripts import platform_report
from pathlib import Path
from tempfile import NamedTemporaryFile

from scripts.access import Denied
from scripts.github_api import Problem
from scripts.policy import ROOT

SCHEMA = "softwarefactory.web-acceptance.v1"
BROWSERS = ("chromium", "firefox", "webkit")
ARCHS = ("amd64", "arm64")
CHECKS = ("build", "http", *BROWSERS, *ARCHS)
TOOLS = ("python", "git", "node", "npm", "playwright", "docker", "buildx")
MAX_SIZE = 32768
SHA = re.compile("[0-9a-f]{40}")


def checkout():
    if not (ROOT / ".git").exists():
        return None, False

    def git(*args):
        return subprocess.check_output(["git", "-C", str(ROOT), *args],
                                       text=True, stderr=subprocess.DEVNULL, timeout=5).strip()
    try:
        commit = git("rev-parse", "HEAD")
        return (commit if SHA.fullmatch(commit) else None,
                not git("status", "--porcelain", "--untracked-files=normal"))
    except (OSError, subprocess.SubprocessError):
        return None, False


def installed():
    if (ROOT / ".git").exists():
        return checkout()[0]
    try:
        sha = (ROOT / "factory-commit.txt").read_text(encoding="ascii").strip()
    except (OSError, UnicodeError):
        sha = os.environ.get("FACTORY_BUILD_SHA", "")
    if not sha:
        try:
            sha = json.loads((ROOT / "apps/factory_dashboard/build/web/version.json").read_text())["commit"]
        except (OSError, ValueError, TypeError, KeyError):
            return None
    return sha if isinstance(sha, str) and SHA.fullmatch(sha) else None


def require(condition):
    if not condition:
        raise ValueError("Invalid acceptance report")


def validate(report):
    require(type(report) is dict and set(report) == {
        "schema", "commit", "clean", "host", "createdAt", "tools", "checks"})
    require(report["schema"] == SCHEMA and type(report["clean"]) is bool)
    sha = report["commit"]
    require((sha is None and not report["clean"]) or
            (isinstance(sha, str) and SHA.fullmatch(sha)))
    require(isinstance(report["createdAt"], str) and
            datetime.fromisoformat(report["createdAt"]).tzinfo is not None)
    require(isinstance(report["host"], str) and re.fullmatch(r"[\w. -]{1,100}", report["host"]))
    tools = report["tools"]
    require(type(tools) is dict and set(tools) == set(TOOLS))
    for value in tools.values():
        require(value is None or isinstance(value, str) and re.fullmatch(r"[\w.+,:() /-]{1,160}", value))
    checks = report["checks"]
    require(type(checks) is dict and set(checks) == set(CHECKS))
    for entry in checks.values():
        require(type(entry) is dict and set(entry) == {"status", "reason", "seconds"})
        require(entry["status"] in ("passed", "failed", "missing", "skipped"))
        require(isinstance(entry["reason"], str) and 0 < len(entry["reason"]) <= 240
                and entry["reason"].isprintable())
        seconds = entry["seconds"]
        require(type(seconds) in (float, int) and 0 <= seconds <= 86400 and math.isfinite(seconds))
    return report


def summary(report, current):
    states = [item["status"] for item in report["checks"].values()]
    result = "failed" if "failed" in states else "incomplete"
    if all(s == "passed" for s in states) and report["clean"] and all(report["tools"].values()):
        result = "passed"
    match = "unknown" if not current or not report["commit"] else (
        "current" if report["commit"] == current else "stale")
    return dict(report=report, current=current, match=match, result=result,
                accepted=result == "passed" and match == "current")


def handle(host, data, user):
    if user["role"] != "admin":
        raise Denied()
    path = host.store.state / ("desktop-acceptance.json" if host.desktop else "web-acceptance.json")
    try:
        incoming = None
        if data.get("action") == "importAcceptance" and isinstance(data.get("report"), dict) and (
                data["report"].get("schema") == platform_report.SCHEMA):
            require(set(data) == {"action", "report"} and len(json.dumps(data["report"])) <= MAX_SIZE)
            incoming = data["report"]
        current = installed()
        if data == {"action": "acceptance"} or incoming is not None:
            if not path.exists():
                return dict(report=None, current=current, platforms=platform_report.overview(host.store.state, current, incoming))
            require(not path.is_symlink() and path.stat().st_size <= MAX_SIZE)
            report = validate(json.loads(path.read_text(encoding="utf-8")))
        else:
            require(set(data) == {"action", "report"} and data["action"] == "importAcceptance")
            report = validate(data["report"])
            raw = json.dumps(report, ensure_ascii=False).encode()
            require(len(raw) <= MAX_SIZE)
            output = NamedTemporaryFile(dir=path.parent, delete=False)
            tmp = Path(output.name)
            try:
                with output:
                    output.write(raw)
                tmp.replace(path)
            finally:
                tmp.unlink(missing_ok=True)
        return dict(summary(report, current), platforms=platform_report.overview(host.store.state, current, incoming))
    except (TypeError, ValueError, OverflowError, RecursionError):
        raise Problem("Invalid acceptance report") from None
    except (OSError, sqlite3.Error):
        raise Problem("Acceptance report not available") from None
