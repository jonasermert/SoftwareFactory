"""Run a disposable Docker persistence test. Never touches the Compose project."""
import argparse
from datetime import datetime, timezone
from http.client import HTTPConnection
import json
import os
from pathlib import Path
import platform
import secrets
import subprocess
import time

from scripts import platform_report, web_smoke
from scripts.acceptance_report import checkout
from scripts.policy import ROOT


def ensure(ok):
    if not ok:
        raise RuntimeError("Platform check failed")


class Evidence:
    def __init__(self, target, mode, commit, version, runtime):
        self.steps = platform_report.TARGETS[target]
        self.data = dict(schema=platform_report.SCHEMA, commit=commit, version=version,
                         target=target, mode=mode, runtime=runtime, checks={})

    def measure(self, key, function, *args):
        checks = self.data["checks"]
        ensure(self.steps[len(checks)] == key)
        start = time.monotonic()
        status = "failed"
        try:
            result = function(*args)
            status = "passed"
            return result
        finally:
            checks[key] = dict(status=status, ms=round((time.monotonic() - start) * 1000))
            print(key, status, flush=True)

    def save(self):
        for step in self.steps:
            self.data["checks"].setdefault(step, dict(status="skipped", ms=0))
        self.data["createdAt"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        platform_report.validate(self.data)
        folder = ROOT / ".factory" / "platform"
        folder.mkdir(parents=True, exist_ok=True)
        path = folder / "{target}-{mode}-{commit}.json".format(**self.data)
        path.write_text(json.dumps(self.data, indent=2), encoding="utf-8")
        print(path.name)


class Client:
    def __init__(self, port=8765):
        self.port = port
        self.headers = {"Origin": f"http://127.0.0.1:{port}", "Content-Type": "application/json"}

    def request(self, route, body=None):
        conn = HTTPConnection("127.0.0.1", self.port, timeout=30)
        try:
            conn.request("GET" if body is None else "POST", "/" + route,
                         None if body is None else json.dumps(body), self.headers)
            response = conn.getresponse()
            ensure(response.status == 200)
            result = json.loads(response.read())
            if route == "api/login":
                self.headers["Cookie"] = response.getheader("Set-Cookie").split(";")[0]
                self.headers["X-Factory-Session"] = str(result["sid"])
            return result
        finally:
            conn.close()

    def login(self, password):
        self.request("api/login", dict(name="probe", password=password))
        ensure(self.request("api/snapshot")["user"]["role"] == "admin")

    def board(self, title, create=False):
        if create:
            self.request("api/tasks", dict(project="demobooks", title=title))
        rows = self.request("api/snapshot")["tasks"]
        ensure(len(rows) == 1 and rows[0]["title"] == title and rows[0]["project"] == "demobooks")

    def ready(self, commit, version):
        for _ in range(60):
            try:
                if self.request("api/health")["status"] == "ok":
                    break
            except OSError:
                pass
            time.sleep(1)
        else:
            raise RuntimeError("Startup timeout")
        info = self.request("version.json")
        ensure(info["commit"] == commit and info["version"] == version)


def exercise(evidence, start, restart, password, port=8765):
    title = secrets.token_hex(16)
    for first in (True, False):
        client = Client(port)

        def boot():
            (start if first else restart)()
            client.ready(evidence.data["commit"], evidence.data["version"])

        evidence.measure("container" if first else "restart", boot)
        evidence.measure("login" if first else "relogin", client.login, password)
        evidence.measure("status" if first else "statusAfter", web_smoke.check, port)
        evidence.measure("board" if first else "persisted", client.board, title, first)


def docker(*args, stdin=None, timeout=120):
    return subprocess.run(["docker", *args], input=stdin, capture_output=True, text=True,
                          timeout=timeout, check=True, cwd=ROOT).stdout.strip()


def run(target, mode):
    arch = target.split("-")[-1]
    commit, clean = checkout()
    ensure(commit and clean)
    ensure(not os.getenv("DOCKER_HOST") and docker("context", "show") == "default")
    machine = {"x86_64": "amd64", "aarch64": "arm64", "arm64": "arm64", "amd64": "amd64"}
    daemon = docker("info", "--format", "{{.Architecture}}").lower()
    if mode != "emulated":
        ensure(machine.get(daemon) == arch and machine.get(platform.machine().lower()) == arch)
        if target == "pi-arm64":
            ensure(mode == "hardware" and Path("/proc/device-tree/model").read_bytes().startswith(b"Raspberry Pi"))
    version = (ROOT / "VERSION").read_text().strip()
    runtime = docker("version", "--format", "{{.Server.Version}}").split("-")[0]
    evidence = Evidence(target, mode, commit, version, runtime)
    name = "factory-probe-" + secrets.token_hex(12)
    password = secrets.token_urlsafe(32)
    image = "linux/" + arch

    def launch():
        docker("run", "-d", "--name", name, "--platform", image, "--read-only",
               "--cap-drop", "ALL", "--security-opt", "no-new-privileges:true",
               "-v", name + ":/data", "-p", "127.0.0.1:8765:8765", name)
        ensure(docker("exec", name, "uname", "-m") in (("aarch64", "arm64") if arch == "arm64" else ("x86_64",)))

    def start():
        docker("buildx", "build", "--platform", image, "--load", "--build-arg",
               "FACTORY_BUILD_SHA=" + commit, "-f", "infrastructure/Dockerfile", "-t", name, ".", timeout=1200)
        ensure(checkout() == (commit, True))
        docker("volume", "create", name)
        launch()
        Client().ready(commit, version)
        docker("exec", "-i", name, "python", "-c",
               "from scripts.access import Access; from pathlib import Path; import sys; "
               "Access(Path('/data/board.sqlite3'), {}).bootstrap('probe',sys.stdin.read())", stdin=password)

    def restart():
        docker("stop", name)
        docker("rm", name)
        launch()

    try:
        exercise(evidence, start, restart, password)
    finally:
        for args in (("rm", "-f", name), ("volume", "rm", name), ("image", "rm", name)):
            try:
                docker(*args)
            except subprocess.SubprocessError:
                print("Check cleanup", args[0], name)
        evidence.save()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=["pi-arm64", "web-amd64"])
    parser.add_argument("--mode", required=True, choices=platform_report.MODES)
    options = parser.parse_args()
    run(options.target, options.mode)
