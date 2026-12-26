"""Authenticated local diagnostics. No commands, network calls or raw probe output."""
from contextlib import closing
from datetime import datetime, timezone
import os
from pathlib import Path
import shutil
import sqlite3
from tempfile import NamedTemporaryFile

from scripts import desktop_checks
from scripts import setup_tools, project_terminal
from scripts.desktop_checkouts import git_executable
from scripts.access import Denied
from scripts.github_api import Problem


def writable(folder):
    # Probe the actual filesystem, including read-only mounts and ACLs.
    with NamedTemporaryFile(dir=folder, prefix=".factory-probe-") as probe:
        probe.write(b"ok")
        probe.flush()
        os.fsync(probe.fileno())
    return True


def database(path):
    with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True, timeout=1)) as db:
        db.execute("SELECT id FROM tasks LIMIT 1").fetchone()
    return os.access(path, os.W_OK)


def readable(folder):
    with os.scandir(folder) as entries:
        next(entries, None)
    return True


def inspect(host, user):
    if user["role"] != "admin":
        raise Denied()
    store = host.store
    checks = []

    def add(key, name, test, success, remedy, required=False):
        try:
            ok = bool(test())
        except (OSError, sqlite3.Error, ValueError, RuntimeError, Problem):
            ok = False
        # Neither paths, command outputs, account data nor exception messages
        # cross the API boundary. Only static descriptions and status codes do.
        checks.append(dict(id=key, name=name, state="ok" if ok else
                           ("blocked" if required else "optional"),
                           next=success if ok else remedy))

    add("profile", "Data folders", lambda: writable(store.state),
        "The profile can store files.",
        "Check write rights and free memory in the data folder, then test again.", True)
    add("board", "Task database", lambda: database(store.db),
        "Task table readable and database file writable.",
        "Check the SQLite file access rights and the last backup.", True)
    add("reports", "Run reports", lambda: readable(store.runs),
        "Report folder readable. New test reports appear in the course of.",
        "Create or readily integrate the report folder for the course.")

    if host.desktop:
        add("backup", "Local backups",
            lambda: writable(store.state / "backups") if (store.state / "backups").exists()
            else os.access(store.state, os.W_OK),
            "Manage backups under data & backups.",
            "Check write privileges in the Windows Profile backup folder.")

    try:
        links = host.links.links()
    except (OSError, ValueError, Problem):
        links = None
    if host.desktop or host.tools or links or links is None:
        add("checkout", "Checkouts",
            lambda: links and all(Path(root).is_dir() for root in links.values()),
            "Reachable assigned folders. Check the git stand before the start.",
            "Under projects → Working copies check the assignments." if host.desktop
            else "The assignments in FACTORY_WEB_CHECKOUTS And then check the folders.")
        add("git", "Git", git_executable,
            "Git is available for local projects.",
            "Deploy Git in the host’s PATH and restart the factory.")
    if host.tools:
        add("flutter", "Flutter SDK", desktop_checks.flutter,
            "Flutter is found. Check dependencies before the first test.",
            "For Flutter tests, check the SDK-bin folder in the host’s PATH and restart the factory.")
    if links:
        add("checkoutWrite", "Writing rights of projects",
            lambda: all(Path(root).is_dir() and os.access(root, os.W_OK) for root in links.values()),
            "The associated folders report write access.",
            "Check the writing rights and write-protected integrations of working copies.")
    if host.tools:
        if os.getenv("FLUTTER_ROOT"):
            add("sdkMatch", "Flutter versions", setup_tools.consistent_sdk,
                "PATH and FLUTTER_ROOT reference the same SDK or the same Flutter version.",
                "PATH and FLUTTER_ROOT pointing to different or unexplained versions. Both are based on the same SDK.")
        ok, note = setup_tools.cache_check()
        checks.append(dict(id="pubCache", name="Package cache",
                           state="ok" if ok else "optional", next=note))
    if os.getenv("FACTORY_CLI") or "FACTORY_CLI_SHA256" in os.environ:
        add("cliBinary", "project CLI", project_terminal.executable,
            "Program file and stored checksum match."
            if "FACTORY_CLI_SHA256" in os.environ else "Program file found. No checksum.",
            "Absolute Path, Right of Execution and FACTORY_CLI_SHA256 check.")
    mode = host.catalog.data["mode"] if host.desktop else None
    if mode == "cli" or (not host.desktop and store.github.targets and
                         not os.getenv("FACTORY_GITHUB_TOKEN_FILE")):
        add("gh", "GitHub CLI", lambda: shutil.which("gh"),
            "The CLI is findable. The notification was not examined.",
            "Check for the GitHub view gh in PATH. The local work remains available.")
    elif not host.desktop and store.github.targets:
        def token_file():
            path = Path(os.environ.get("FACTORY_GITHUB_TOKEN_FILE", ""))
            return path.is_file() and os.access(path, os.R_OK) and path.stat().st_size > 0
        add("githubFile", "GitHub-Zugriffsdatei", token_file,
            "The file is accessible. The content was not read.",
            "Check integration and read rights of the configured GitHub file.")

    return dict(schema="softwarefactory.setup.v1",
                host="windows" if host.desktop else "server",
                at=datetime.now(timezone.utc).isoformat(timespec="seconds"), checks=checks)
