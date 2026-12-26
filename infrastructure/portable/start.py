"""Software Factory · local dashboard launcher."""
import argparse
from getpass import getpass
import hashlib
import os
from pathlib import Path
import shutil
import re
import socket
import sqlite3
import subprocess
import sys
import tempfile
import threading
import webbrowser
import zipfile


def state_dir():
    if os.getenv("FACTORY_STATE"):
        return Path(os.environ["FACTORY_STATE"]).expanduser().resolve()
    home = Path.home()
    roots = [Path(os.environ["FACTORY_ROOT"]).expanduser()] if os.getenv("FACTORY_ROOT") else []
    roots.extend([Path.cwd(), home / "IdeaProjects/softwarefactory", home / "IdeaProjects/SoftwareFactory",
                  home / "softwarefactory"])
    paths = [root.resolve() / ".factory" for root in roots
             if (root / "scripts/dashboard.py").is_file() and (root / "config/projects.yaml").is_file()]
    standalone = home / ".softwarefactory"
    existing = list(dict.fromkeys(p for p in paths + [standalone] if (p / "board.sqlite3").is_file()))
    if len(existing) > 1:
        sys.exit("Multiple databases found. Bitte --state VERZEICHNIS angeben.\n" +
                 "\n".join(map(str, existing)))
    return (existing or paths or [standalone])[0]


def ensure_account(access):
    with access.transaction() as db:
        accounts = dict(db.execute("SELECT name,role FROM accounts"))
    if not accounts:
        print("First start · Administrator admin")
        while True:
            password = getpass("New password (15–256 Characters): ")
            if not 15 <= len(password) <= 256:
                print("Please 15 until 256 Enter the character.")
            elif password != getpass("Repeat the password: "):
                print("Passwords do not match.")
            else:
                access.bootstrap("admin", password)
                return


def connection_hint(port):
    if os.name != "posix":
        return
    import pwd
    login = pwd.getpwuid(os.getuid()).pw_name
    host = socket.gethostname()
    if sys.platform == "darwin":
        try:
            host = subprocess.check_output(
                ["/usr/sbin/scutil", "--get", "LocalHostName"], text=True,
                stderr=subprocess.DEVNULL, timeout=3).strip() + ".local"
        except (OSError, subprocess.SubprocessError):
            pass
    if all(re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]*", s) for s in (login, host)):
        print("Second computer on the same network with SSH access to the host:")
        print(f"ssh -NT -o ExitOnForwardFailure=yes -L 127.0.0.1:{port}:127.0.0.1:{port} {login}@{host}",
              flush=True)


def start(root, args):
    from scripts.dashboard import Store, WEB, handler, ThreadingHTTPServer
    from scripts.pilot import refresh
    if not hasattr(hashlib, "scrypt"):
        sys.exit("This Python version does not include scrypt. Please, please python 3.12 Use with OpenSSL.")
    state = args.state.expanduser().resolve() if args.state else state_dir()
    print("Data folders:", state, flush=True)
    os.environ["FACTORY_STATE"] = str(state)
    runs = Path(os.environ.get("FACTORY_RUNS", state / "runs"))
    store = Store(state, runs)
    with ThreadingHTTPServer(("127.0.0.1", args.port), handler(store, WEB, args.port)) as server:
        ensure_account(store.access)
        folder = state / "pilot"
        folder.mkdir(exist_ok=True)
        plan = folder / "plan.yaml"
        if not plan.exists():
            shutil.copyfile(root / "campaigns/regression-pilot.yaml", plan)
        url = f"http://127.0.0.1:{args.port}/"
        print(f"Software Factory · {url} · Quit with Ctrl+C", flush=True)
        connection_hint(args.port)
        def update():
            try:
                if not shutil.which("gh") or subprocess.run(
                        ["gh", "auth", "status", "--hostname", "github.com"], timeout=10,
                        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
                    print("Pilots offline. For GitHub retrieval use gh auth login.", flush=True)
                    return
                refresh(store.access, plan)
                print("Pilot interrogation ended. Under projects → Pilots loading the stand.", flush=True)
            except Exception as exc:
                print("Pilot query failed:", exc, flush=True)
        if not args.offline:
            threading.Thread(target=update, daemon=True).start()
        if not args.no_browser:
            threading.Timer(0.35, webbrowser.open, args=[url]).start()
        try:
            server.serve_forever()
        finally:
            store.overview.monitor.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--state", type=Path, help="Folders with board.sqlite3")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--offline", action="store_true", help="Skip pilot query")
    parser.add_argument("--no-browser", action="store_true", help="Do not open a browser")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error("Invalid port")
    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix="softwarefactory-") as work:
        root = Path(work)
        with zipfile.ZipFile(sys.argv[0]) as package:
            package.extractall(root)
        sys.path.insert(0, work)
        start(root, args)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nDashboard beendet.")
    except (OSError, sqlite3.Error, ValueError, EOFError) as exc:
        sys.exit(f"Start failed: {exc}")
