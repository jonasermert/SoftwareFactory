"""Explicit Flutter checks for verified local worktrees. No user-defined commands."""
import codecs
import json
import os
from pathlib import Path
import re
import signal
import sqlite3
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from uuid import uuid4

from scripts.diagnostics import arguments, diagnosis, source
from scripts.desktop_checkouts import inspect, git_executable
from scripts.evidence import coverage_file, fresh_coverage, stamp
from scripts.github_api import Problem

COMMANDS = {"analyze": ["analyze", "--no-pub"], "test": ["test", "--no-pub", "--reporter", "expanded"]}
COMMANDS["outdated"] = ["pub", "outdated", "--json"]
COMMANDS["coverage"] = ["test", "--no-pub", "--coverage", "--reporter", "expanded"]
LIMIT = 24000
TIMEOUT = 30 * 60


def flutter():
    name = "flutter.bat" if os.name == "nt" else "flutter"
    for folder in os.get_exec_path():
        path = Path(folder) / name
        if path.is_absolute() and path.is_file() and os.access(path, os.X_OK):
            return str(path.resolve())
    raise Problem("sdk")


def start_issue():
    try:
        if not git_executable():
            return "git"
        flutter()
    except (OSError, Problem, RuntimeError):
        return "sdk"
    return None


def command_args(mode):
    if mode in ("packageGet", "packageGetOffline"):
        return ["pub", "get", "--no-example", *(["--offline"] if mode=="packageGetOffline" else [])]
    if mode == "releaseGet":
        return ["pub", "get", "--enforce-lockfile", "--no-example"]
    if mode in ("releaseWeb", "releaseApk", "releaseWindows"):
        return ["build", mode[7:].lower(), "--release", "--no-pub"]
    if mode == "syncLock":
        return ["pub", "get", "--offline", "--enforce-lockfile", "--no-example"]
    if mode.startswith("upgrade:"):
        match = re.fullmatch(r"upgrade:(offline:)?([a-zA-Z_][a-zA-Z_0-9]{0,127})", mode)
        if not match:
            raise Problem("invalid")
        return ["pub", "upgrade", "--no-example", *(["--offline"] if match[1] else []), match[2]]
    return COMMANDS[mode]


def worker():
    # Windows only. Wait for the parent to assign this process to its kill-on-close
    # job before starting flutter.bat. No project path is interpolated into cmd.
    import ctypes
    ctypes.windll.kernel32.SetDllDirectoryW(None)
    mode, directory, target = json.loads(sys.stdin.buffer.readline())
    sdk = flutter()
    if any(c in sdk for c in '"%\r\n'):
        return 2
    if target:
        # Never pass names from a log to cmd.exe or flutter.bat.
        cache = Path(sdk).parent / "cache"
        os.environ["FLUTTER_ROOT"] = str(cache.parent.parent)
        return subprocess.call([str(cache / "dart-sdk/bin/dart.exe"), str(cache / "flutter_tools.snapshot"),
                                "--suppress-analytics", *command_args(mode), *arguments(target)],
                               cwd=directory, stdin=subprocess.DEVNULL)
    cmd = str(Path(os.environ["SystemRoot"]) / "System32/cmd.exe")
    args = f'"{cmd}" /d /v:off /s /c ""{sdk}" --suppress-analytics {" ".join(command_args(mode))}"'
    return subprocess.call(args, executable=cmd, cwd=directory, stdin=subprocess.DEVNULL)


def spawn(mode, directory, target=None):
    sdk = flutter()
    env = {k: v for k, v in os.environ.items()
           if not k.upper().startswith(("GH_", "GITHUB_", "FACTORY_", "GIT_", "PYTHON"))
           and not re.search("TOKEN|PASSWORD|SECRET|API_KEY", k, re.I)}
    env.update(FLUTTER_SUPPRESS_ANALYTICS="true", DART_SUPPRESS_ANALYTICS="true", CI="true")
    options = dict(env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if os.name != "nt":
        process = subprocess.Popen([sdk, "--suppress-analytics", *command_args(mode), *(arguments(target) if target else [])], cwd=directory, start_new_session=True,
                                   stdin=subprocess.DEVNULL, **options)

        def stop():
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass

        return process, stop

    import win32job
    # pywin32 312 rejects None for the name. Never share a job across runs.
    job = win32job.CreateJobObject(None, f"SoftwareFactory-{uuid4().hex}")
    limits = win32job.QueryInformationJobObject(job, win32job.JobObjectExtendedLimitInformation)
    limits["BasicLimitInformation"]["LimitFlags"] |= win32job.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
    win32job.SetInformationJobObject(job, win32job.JobObjectExtendedLimitInformation, limits)
    if getattr(sys, "frozen", False):
        args = [sys.executable, "--flutter-worker"]
    else:
        args = [sys.executable, "-m", "scripts.desktop_checks", "--flutter-worker"]
    process = subprocess.Popen(args, cwd=Path(__file__).resolve().parents[1], stdin=subprocess.PIPE,
                               creationflags=subprocess.CREATE_NO_WINDOW, **options)
    try:
        win32job.AssignProcessToJobObject(job, int(process._handle))
        process.stdin.write((json.dumps([mode, directory, target]) + "\n").encode())
        process.stdin.close()
    except Exception:
        process.kill()
        process.wait()
        job.Close()
        raise
    return process, job.Close


def console(text):
    text = re.sub(r"\x1b\[[0-9;?]*[a-zA-Z]", "", text.replace("\r\n", "\n").replace("\r", "\n"))
    text = re.sub(r"(?i)(bearer\s+|(?:password|token|secret|api_key)\s*[:=]\s*)\S+", r"\1***", text)
    return re.sub(r"(?:gh[pousr]_|github_pat_)[a-zA-Z0-9_]+", "***", text)


def outdated_packages(text):
    """Retain package versions only, never repository URLs or credentials."""
    data = json.loads(text)
    result = []
    for package in data["packages"]:
        name = package["package"]
        if not re.fullmatch(r"[a-zA-Z0-9_]+", name):
            raise ValueError()
        versions = {k: (package.get(k) or {}).get("version") for k in ("current", "resolvable", "latest")}
        if any(v is not None and (not isinstance(v, str) or len(v)>100) for v in versions.values()):
            raise ValueError()
        if versions["current"] and versions["latest"] and versions["current"] != versions["latest"]:
            result.append(dict(name=name, direct=package.get("kind") in ("direct", "dev"), **versions))
    return sorted(result, key=lambda p: (not p["direct"], p["name"]))


class Checks:
    def __init__(self, checkouts):
        self.checkouts = checkouts
        self.db = checkouts.store.state / "flutter-checks.sqlite3"
        self.lock = threading.Lock()
        self.thread = None
        self.cancel = threading.Event()
        self.active = None
        self.unsaved = None
        self.syncing = False

    def connect(self):
        db = sqlite3.connect(self.db, timeout=1)
        db.execute("""CREATE TABLE IF NOT EXISTS checks (
            id TEXT PRIMARY KEY, project TEXT NOT NULL, summary TEXT NOT NULL, output TEXT NOT NULL)""")
        return db

    def save(self, result):
        db = self.connect()
        try:
            with db:
                summary = {k: v for k, v in result.items() if k != "output"}
                db.execute("INSERT INTO checks VALUES (?,?,?,?)",
                           (result["id"], result["key"], json.dumps(summary), result["output"]))
                db.execute("""DELETE FROM checks WHERE project=? AND rowid NOT IN
                    (SELECT rowid FROM checks WHERE project=? ORDER BY rowid DESC LIMIT 50)""",
                           (result["key"], result["key"]))
        finally:
            db.close()

    def history(self, key, selected):
        db = self.connect()
        try:
            rows = [json.loads(row[0]) for row in db.execute(
                "SELECT summary FROM checks WHERE project=? ORDER BY rowid DESC LIMIT 50", (key,))]
            output = None
            if rows:
                item = db.execute("SELECT output FROM checks WHERE project=? AND id=?",
                                  (key, selected or rows[0]["id"])).fetchone()
                output = item[0] if item else None
            return rows, output
        finally:
            db.close()

    def finding(self, key, data, directory):
        selected, index = data.get("selected"), data.get("index")
        if not isinstance(selected, str) or not selected or type(index) is not int or index < 0:
            raise Problem("invalid")
        rows, output = self.history(key, selected)
        item = diagnosis(rows, selected, output, self.checkouts.store.projects[key]["name"])
        if not item or index >= len(item["findings"]):
            raise Problem("invalid")
        row = next(r for r in rows if r["id"] == selected)
        if row["directory"] != str(directory) or data.get("directory") != str(directory):
            raise Problem("changed")
        return row, item["findings"][index]

    def start(self, key, mode, directory, *, trigger="manual", expected=None, retry=None, bench=None):
        if mode not in COMMANDS:
            raise Problem("invalid")
        if self.syncing or (self.thread and self.thread.is_alive()):
            raise Problem("busy")
        path = self.checkouts.links().get(key)
        if not path:
            raise Problem("missing")
        row = inspect(Path(path), self.checkouts.store.projects, key)
        if row["directory"] != directory or (expected and expected != (row["branch"], row["commit"])):
            raise Problem("changed")
        series = {}
        if bench is not None:
            if (not isinstance(bench, dict) or mode not in ("analyze", "test")
                    or type(bench.get("count")) is not int or bench["count"] not in (3, 5, 10)):
                raise Problem("invalid")
            if row["changes"] or row["commit"] == "(initial)":
                raise Problem("dirty")
            series = dict(series=uuid4().hex, attempt=1, count=bench["count"])
            if "previous" in bench:
                history, _ = self.history(key, None)
                previous = next((r for r in history if r["id"] == bench["previous"]), None)
                if (not previous or previous.get("trigger") != "bench"
                        or previous["mode"] != mode or previous["count"] != bench["count"]
                        or previous["attempt"] >= bench["count"]
                        or previous["status"] not in ("passed", "failed")
                        or any(r.get("series") == previous["series"]
                               and r["attempt"] > previous["attempt"] for r in history)):
                    raise Problem("invalid")
                if any(previous[k] != row[k] for k in ("commit", "branch", "directory")):
                    raise Problem("changed")
                series.update(series=previous["series"], attempt=previous["attempt"] + 1)
            if trigger == "scheduledBench":
                series["scheduled"] = True
            trigger = "bench"
        flutter()
        self.cancel.clear()
        record = dict(row, trigger=trigger, id=uuid4().hex, mode=mode, status="running", output="", truncated=False,
                      started=datetime.now(timezone.utc).isoformat(timespec="seconds"), seconds=0, **series)
        if retry:
            old, finding = self.finding(key, retry, directory)
            if "target" not in finding or mode != "test":
                raise Problem("invalid")
            source(directory, finding["target"]["file"])
            record.update(target=finding["target"], rerunOf=old["id"])
        self.active = record
        self.thread = threading.Thread(target=self.run, args=(record,), daemon=True)
        self.thread.start()
        return record["id"]

    def run(self, record):
        start = time.monotonic()
        status, code = "error", None
        try:
            args = (record["mode"], record["directory"])
            if record["mode"] == "coverage":
                package = Path(record["directory"])
                previous = stamp(coverage_file(package))
            process, stop = spawn(*args, record["target"]) if "target" in record else spawn(*args)

            package_data = bytearray()

            def read():
                decoder = codecs.getincrementaldecoder("utf-8")("replace")
                with process.stdout as stream:
                    while True:
                        block = stream.read1(4096)
                        if record["mode"] == "outdated" and len(package_data) <= 4000000:
                            package_data.extend(block)
                        text = decoder.decode(block, final=not block)
                        with self.lock:
                            full = record["output"] + text
                            record["truncated"] |= len(full) > LIMIT
                            record["output"] = full[-LIMIT:]
                        if not block:
                            return

            reader = threading.Thread(target=read, daemon=True)
            reader.start()
            try:
                while process.poll() is None:
                    elapsed = time.monotonic() - start
                    with self.lock:
                        record["seconds"] = round(elapsed, 1)
                    if self.cancel.wait(0.1):
                        status = "cancelled"
                        break
                    if elapsed >= TIMEOUT:
                        status = "timeout"
                        break
                else:
                    code = process.returncode
                    status = "passed" if code == 0 else "failed"
            finally:
                stop()
                process.wait(timeout=2)
                reader.join(1)
            if record["mode"] == "coverage" and status == "passed":
                try:
                    record["coverage"] = fresh_coverage(package, previous, 0)
                except (ValueError, OSError):
                    status = "error"
                    record["output"] += "\nNo new valid LCOV measurement."
            if record["mode"] == "analyze" and status in ("passed", "failed"):
                levels = re.findall(r"^\s*(error|warning|info)\s+[-•]", record["output"], re.M | re.I)
                record["findings"] = {level: sum(v.lower() == level for v in levels)
                                      for level in ("error", "warning", "info")}
        except Exception:
            status = "error"
        with self.lock:
            if record["mode"] == "outdated" and status == "passed":
                try:
                    if len(package_data) > 4000000:
                        raise ValueError()
                    packages = outdated_packages(package_data)
                    record["packages"] = packages
                    record["output"] = "\n".join(f"{p['name']}  {p['current']} → {p['latest']}" for p in packages) or "All packages currently."
                    record["truncated"] = len(record["output"]) > LIMIT
                    record["output"] = record["output"][:LIMIT]
                except (KeyError, ValueError, TypeError, RecursionError, AttributeError):
                    status = "error"
                    record["output"] = "Package data could not be read."
            result = dict(record, status=status, code=code, seconds=round(time.monotonic()-start, 2),
                          output=console(record["output"]))
            try:
                self.save(result)
                if self.unsaved and self.unsaved["key"] == result["key"]:
                    self.unsaved = None
            except sqlite3.Error:
                self.unsaved = result
            self.active = None

    def handle(self, payload):
        key = payload["key"]
        if key not in self.checkouts.store.projects:
            raise Problem("invalid")
        action = payload["action"]
        launched = None
        if action == "start":
            launched = self.start(key, payload["mode"], payload["directory"], bench=payload.get("bench"))
        elif action == "rerun":
            self.start(key, "test", payload["directory"], retry=payload)
            payload = dict(payload, selected=None)
        elif action == "cancel":
            with self.lock:
                if self.active and self.active["key"] == key and self.active["id"] == payload.get("id"):
                    self.cancel.set()
        elif action != "status":
            raise Problem("invalid")
        with self.lock:
            current = self.active
            live = None
            if current and current["key"] == key:
                live = dict(current, output=console(current["output"]))
            try:
                history, output = self.history(key, payload.get("selected"))
            except sqlite3.Error:
                return dict(active=live, history=[], error="storage",
                            unsaved=self.unsaved if self.unsaved and self.unsaved["key"] == key else None)
            report = None if live else diagnosis(history, payload.get("selected"), output,
                                                  self.checkouts.store.projects[key].get("name"))
            return dict(active=live, history=history, output=output, diagnosis=report,
                        startIssue=start_issue(),
                        **({"launched": launched} if launched else {}),
                        busy=current["key"] if current else None,
                        unsaved=self.unsaved if self.unsaved and self.unsaved["key"] == key else None)

    def close(self):
        self.cancel.set()
        if self.thread:
            self.thread.join(2)


if __name__ == "__main__" and sys.argv[1:] == ["--flutter-worker"]:
    sys.exit(worker())
