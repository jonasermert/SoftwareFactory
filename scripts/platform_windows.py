"""Exercise an installed Windows engine on a disposable hosted runner."""
from contextlib import contextmanager
import json
import os
from pathlib import Path
import platform
import secrets
import shutil
import subprocess
from tempfile import TemporaryDirectory
from threading import Timer
import time

from scripts.desktop_updates import installed
from scripts.platform_acceptance import Evidence, ensure
from scripts.policy import ROOT


@contextmanager
def engine(command, profile):
    env = dict(os.environ, FACTORY_STATE=str(profile), PYTHONPATH=str(ROOT),
               CI="true", FLUTTER_SUPPRESS_ANALYTICS="true", DART_SUPPRESS_ANALYTICS="true")
    with subprocess.Popen(command, cwd=profile, env=env, text=True, encoding="utf-8",
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL) as process:
        timer = Timer(300, process.kill)
        timer.start()

        def call(route, **body):
            process.stdin.write(json.dumps(dict(path=route, body=json.dumps(body))) + "\n")
            process.stdin.flush()
            reply = json.loads(process.stdout.readline())
            ensure(reply["status"] == 200)
            return reply["body"]

        try:
            yield call
        finally:
            process.stdin.close()
            process.wait()
            timer.cancel()
            ensure(process.returncode == 0)


def flutter_check(call, repo):
    app = repo / "app"
    (app / "test").mkdir(parents=True)
    (app / "pubspec.yaml").write_text("""name: demonested
environment:
  sdk: ^3.5.0
dependencies:
  flutter: {sdk: flutter}
dev_dependencies:
  flutter_test: {sdk: flutter}
""")
    (app / "test/probe_test.dart").write_text(
        "import 'package:flutter_test/flutter_test.dart';\n"
        "void main() {test('probe', () => expect(1 + 1, 2));}\n")
    for args in (["git", "init", "-b", "main"],
                 ["git", "remote", "add", "origin", "https://github.com/sample_apps/demonested.git"],
                 ["git", "add", "app"],
                 ["git", "-c", "user.name=Probe", "-c", "user.email=probe@example.invalid", "commit", "-m", "probe"],
                 [shutil.which("flutter"), "pub", "get", "--offline"]):
        subprocess.run(args, cwd=repo if args[0] == "git" else app, check=True, timeout=60,
                       capture_output=True, env=dict(os.environ, CI="true", FLUTTER_SUPPRESS_ANALYTICS="true"))
    call("checkouts", action="link", key="demonested", path=str(repo))
    job = call("checks", action="start", key="demonested", mode="test", directory=str(app))["launched"]
    for _ in range(120):
        history = call("checks", action="status", key="demonested")["history"]
        if history and history[0]["id"] == job:
            ensure(history[0]["status"] == "passed")
            return
        time.sleep(1)
    raise RuntimeError("Flutter timeout")


def exercise(evidence, command, folder):
    profile = folder / "profile"
    profile.mkdir()
    password = secrets.token_urlsafe(24)

    def login(call, first):
        call("setup" if first else "login", name="admin", password=password)
        ensure(call("snapshot")["user"]["role"] == "admin")
        ensure(call("overview", action="acceptance")["current"] == evidence.data["commit"])
        ensure(call("updates", action="version")["installed"] == evidence.data["version"])

    def backup(call):
        call("tasks", project="demobooks", title="probe")
        call("tasks", id=1, revision=1, comment="probe")
        data = call("overview", action="createBackup")
        item = next(row for row in data["backups"] if row["file"] == data["created"])
        ensure(item["eligible"])
        call("tasks", project="demobooks", title="later")
        return dict(file=item["file"], sha256=item["sha256"])

    def persisted(call):
        ensure([row["title"] for row in sorted(call("snapshot")["tasks"], key=lambda r: r["id"])]
               == ["probe", "later"])
        ensure(call("checks", action="status", key="demonested")["history"][0]["status"] == "passed")

    def rehearsal(call, selected):
        report = call("overview", action="probeBackup", **selected)["report"]
        ensure(report["tasks"] == report["comments"] == 1 and report["sha256"] == selected["sha256"])
        persisted(call)

    with engine(command, profile) as call:
        evidence.measure("login", login, call, True)
        evidence.measure("flutter", flutter_check, call, folder / "fixture")
        selected = evidence.measure("backup", backup, call)
    with engine(command, profile) as call:
        evidence.measure("restart", lambda: ensure(call("status")["components"]["api"]))
        evidence.measure("relogin", login, call, False)
        evidence.measure("persisted", persisted, call)
        evidence.measure("rehearsal", rehearsal, call, selected)


def measure_install(install, exe, mode="vm"):
    ensure(platform.system() == "Windows" and platform.machine().lower() in ("amd64", "x86_64"))
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    report = Evidence("windows-amd64", mode, commit, installed(), platform.version())
    try:
        report.measure("install", install)
        with TemporaryDirectory() as tmp:
            exercise(report, [str(exe)], Path(tmp).resolve())
    finally:
        report.save()


def observe_install(mode):
    """Observe the normal interactive installer, without installing or removing anything."""
    ensure(os.name == "nt" and mode in ("hardware", "vm", "emulated"))
    import winreg
    key = r"Software\Microsoft\Windows\CurrentVersion\Uninstall\jonasermert.SoftwareFactory_is1"
    app = Path(os.environ["LOCALAPPDATA"]) / "Programs" / "SoftwareFactory"
    exe = app / "engine" / "FactoryEngine.exe"
    ensure(not app.exists())
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key):
            raise RuntimeError("Existing installation detected")
    except FileNotFoundError:
        pass

    def observe():
        input("Complete Setup in the default folder, leave app closed and press Enter. ")
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key) as entry:
            ensure(winreg.QueryValueEx(entry, "DisplayVersion")[0] == installed())
        ensure(exe.is_file() and (app / "SoftwareFactory.exe").is_file())

    measure_install(observe, exe, mode)


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="Check installation in the fresh Windows profile")
    parser.add_argument("--mode", required=True, choices=["hardware", "vm", "emulated"])
    observe_install(parser.parse_args().mode)
