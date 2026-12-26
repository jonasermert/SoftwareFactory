"""Profile-local links to existing Flutter worktrees. Never fetch, clone or switch."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from threading import Event, Thread

import yaml

from scripts.github_api import Problem


def git_executable():
    return shutil.which("git.exe" if os.name == "nt" else "git")


def git(root, *args, optional=False):
    binary = git_executable()
    if not binary:
        raise Problem("git")
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith("GIT_")}
    env.update(GIT_OPTIONAL_LOCKS="0", GIT_TERMINAL_PROMPT="0", GIT_NO_LAZY_FETCH="1")
    try:
        proc = subprocess.run([binary, "-C", str(root), "-c", "core.fsmonitor=false",
                               "-c", "core.untrackedCache=false", *args],
                              env=env, stdin=subprocess.DEVNULL, capture_output=True, timeout=5,
                              creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except (OSError, subprocess.TimeoutExpired):
        raise Problem("unreadable") from None
    if proc.returncode and not (optional and proc.returncode == 1):
        raise Problem("unreadable")
    return proc.stdout.decode("utf-8", "replace").rstrip("\r\n")


def identify(root, projects):
    if not root.is_absolute() or not (root / ".git").exists():
        raise Problem("missing")
    if Path(git(root, "rev-parse", "--show-toplevel")).resolve() != root.resolve():
        raise Problem("missing")
    url = git(root, "remote", "get-url", "--all", "origin")
    match = re.fullmatch(r"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)"
                         r"([a-z0-9][a-z0-9_-]{0,38}/[a-z0-9_.-]+?)(?:\.git)?/?", url, re.I | re.ASCII)
    if not match:
        raise Problem("origin")
    matches = [(key, p) for key, p in projects.items()
               if p["repository"].lower() == match[1].lower() and p["type"].startswith("flutter-")
               and p.get("available", True)]
    if len(matches) != 1:
        raise Problem("origin")
    key, p = matches[0]
    directory = (root / p.get("directory", ".")).resolve()
    spec = directory / "pubspec.yaml"
    if (not directory.is_relative_to(root.resolve()) or spec.is_symlink() or
            not spec.is_file() or spec.stat().st_size > 262144):
        raise Problem("manifest")
    try:
        data = yaml.safe_load(spec.read_text(encoding="utf-8"))
        if data["name"] != p["name"] or data["dependencies"]["flutter"]["sdk"] != "flutter":
            raise Problem("manifest")
    except (TypeError, KeyError, ValueError, yaml.YAMLError, RecursionError):
        raise Problem("manifest") from None
    return key, directory


def inspect(root, projects, expected=None):
    key, directory = identify(root, projects)
    if expected is not None and key != expected:
        raise Problem("origin")
    # git status can invoke external clean filters. Do not execute repository tools.
    filters = git(root, "config", "--name-only", "--get-regexp", r"^filter\..*\.(process|clean)$",
                  optional=True)
    overrides = []
    if filters:
        # Git for Windows typically registers Git LFS globally. Disable all external filters.
        for field in filters.splitlines():
            if not re.fullmatch(r"filter\.[a-zA-Z0-9_.-]+\.(clean|process)", field):
                raise Problem("filter")
            overrides.extend(["-c", field + "=", "-c", field.rsplit(".", 1)[0] + ".required=false"])
    output = git(root, *overrides, "status", "--porcelain=v2", "--branch", "-z",
                 "--no-renames", "--ignore-submodules=all", "--untracked-files=normal")
    fields = [s for s in output.split("\0") if s]
    head = next(s[14:] for s in fields if s.startswith("# branch.head "))
    oid = next(s[13:] for s in fields if s.startswith("# branch.oid "))
    if head == "(detached)":
        head = "HEAD · " + oid[:8]
    return dict(key=key, path=str(root), directory=str(directory), branch=head, commit=oid,
                changes=sum(not s.startswith("# ") for s in fields))


def editor_args(editor, directory, point):
    if not point:
        return [str(directory)]
    path, line, column = point
    if editor == "Cursor.exe":
        return ["--goto", f"{path}:{line}:{column}"]
    return ["--line", str(line), "--column", str(column), str(path)]


def launch(editor, directory, point=None):
    if editor not in ("idea64.exe", "Cursor.exe"):
        raise Problem("editor")
    candidates = []
    for env in ("LOCALAPPDATA", "ProgramFiles"):
        if not os.getenv(env):
            continue
        base = Path(os.environ[env])
        if env == "LOCALAPPDATA":
            base /= "Programs"
        if editor == "Cursor.exe":
            candidates.append(base / "cursor" / editor)
        else:
            for parent in (base / "JetBrains", base):
                candidates.extend(sorted(parent.glob("IntelliJ IDEA*/bin/idea64.exe"), reverse=True))
    for folder in os.get_exec_path():
        if Path(folder).is_absolute():
            candidates.append(Path(folder) / editor)
    exe = next((p for p in candidates if p.is_file()), None)
    if not exe:
        raise Problem("editor")
    try:
        subprocess.Popen([str(exe), *editor_args(editor, directory, point)], cwd=exe.parent, stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        raise Problem("editor") from None


def roots(folder, cancel):
    if not folder.is_absolute() or not folder.is_dir():
        raise Problem("missing")
    seen = 0
    for base, children, _ in os.walk(folder):
        current = Path(base)
        if cancel.is_set():
            return
        seen += 1
        if seen > 2000:
            raise Problem("limit")
        if (current / ".git").exists():
            children.clear()
            yield current
        elif len(current.relative_to(folder).parts) >= 2:
            children.clear()
        else:
            children[:] = sorted(n for n in children if not n.startswith(".") and
                                 n not in ("build", "node_modules", "vendor") and
                                 not (current / n).is_symlink() and not getattr(current / n, "is_junction", lambda: False)())


class Checkouts:
    def __init__(self, store):
        self.store = store
        self.file = store.state / "checkouts.json"
        self.thread = None
        self.cancel = Event()
        self.owner = None
        self.rows = []
        self.failure = None

    def links(self):
        if not self.file.exists():
            return {}
        try:
            data = json.loads(self.file.read_text(encoding="utf-8"))
            if isinstance(data, dict) and all(isinstance(v, str) and Path(v).is_absolute()
                                              for v in data.values()):
                return data
        except (ValueError, OSError):
            pass
        raise Problem("storage")

    def save(self, links):
        with tempfile.TemporaryDirectory(dir=self.store.state) as tmp:
            file = Path(tmp) / "links"
            file.write_text(json.dumps(links), encoding="utf-8")
            os.replace(file, self.file)

    def start(self, links, folder, sid):
        self.cancel.clear()
        self.owner, self.rows, self.failure = sid, [], None
        projects = dict(self.store.projects)

        def scan():
            try:
                targets = ((None, root) for root in roots(folder, self.cancel)) if folder else (
                    (key, Path(path)) for key, path in links.items())
                for key, root in targets:
                    if self.cancel.is_set():
                        return
                    try:
                        row = inspect(root, projects, key)
                    except (Problem, OSError, ValueError, RuntimeError, StopIteration) as exc:
                        reason = str(exc) if isinstance(exc, Problem) else "unreadable"
                        if reason == "git":
                            raise
                        row = dict(key=key, path=str(root), error=reason)
                    self.rows.append(row)
            except Exception as exc:
                self.failure = str(exc) if isinstance(exc, Problem) else "unreadable"

        self.thread = Thread(target=scan, daemon=True)
        self.thread.start()

    def handle(self, payload, sid):
        links = self.links()
        action = payload.get("action")
        running = self.thread and self.thread.is_alive()
        if running and (self.owner != sid or action not in ("status", "cancel")):
            raise Problem("busy")
        if action in ("scan", "refresh"):
            self.start(links, Path(payload["path"]) if action == "scan" else None, sid)
        elif action == "cancel":
            self.cancel.set()
        elif action in ("link", "unlink", "open"):
            key = payload["key"]
            if action == "unlink":
                links.pop(key, None)
                self.save(links)
                self.start(links, None, sid)
            else:
                root = Path(payload["path"] if action == "link" else links[key])
                found, directory = identify(root, self.store.projects)
                if found != key:
                    raise Problem("origin")
                if action == "link":
                    links = {k: v for k, v in links.items() if Path(v) != root}
                    links[key] = str(root)
                    self.save(links)
                else:
                    launch(payload["editor"], directory)
        elif action != "status":
            raise Problem("invalid")
        active = bool(self.thread and self.thread.is_alive())
        rows = list(self.rows) if self.owner == sid else []
        return dict(running=active, links=links, rows=rows if not active else [],
                    count=len(rows), failure=self.failure if self.owner == sid else None)
