"""Explicit CLI only, for trusted projects. No SDK commands through the dashboard."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import subprocess
import tempfile
import time

from .b421 import local_copy

TARGETS = {
    "checks": [],
    "web": ["build","web","--release","--no-pub"],
    "wasm": ["build","web","--release","--wasm","--no-pub"],
    "windows": ["build","windows","--release","--no-pub"],
    "linux": ["build","linux","--release","--no-pub"],
    "macos": ["build","macos","--release","--no-pub"],
    "ios": ["build","ios","--simulator","--debug","--no-codesign","--no-pub"],
    "apk": ["build","apk","--debug","--no-pub"],
}
HOSTS = {"ios":"Darwin","macos":"Darwin","linux":"Linux","windows":"Windows"}


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def command(binary, args, folder, timeout):
    start = time.monotonic()
    with tempfile.TemporaryFile() as output:
        try:
            proc = subprocess.run([str(binary),*args], cwd=folder, stdin=subprocess.DEVNULL,
                                  stdout=output, stderr=subprocess.STDOUT, timeout=timeout,
                                  env={**os.environ,"CI":"true","FLUTTER_SUPPRESS_ANALYTICS":"true"})
            code = proc.returncode
        except subprocess.TimeoutExpired:
            code = None
        output.seek(0)
        fingerprint = hashlib.file_digest(output,"sha256").hexdigest()
        version = {}
        if code==0 and args[0]=="--version":
            output.seek(0)
            meta = json.loads(output.read(65536))
            version = {k:meta[k] for k in ("frameworkVersion","frameworkRevision","dartSdkVersion")
                       if isinstance(meta.get(k),str)}
            if len(version)!=3:
                raise ValueError("Incomplete SDK version")
    return dict(args=args,exit=code,timedOut=code is None,seconds=round(time.monotonic()-start,3),
                sdk=version, logSha256=fingerprint)


def plan(target, integration=None):
    if target in HOSTS and HOSTS[target]!=platform.system():
        raise ValueError("Host does not fit the target")
    steps = [["--version","--machine"],["pub","get","--offline"],
             ["analyze","--no-pub"],["test","--no-pub","--coverage"]]
    if integration:
        if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._:-]{0,100}",integration):
            raise ValueError("Device identification")
        steps.append(["test","integration_test","--no-pub","-d",integration])
    if TARGETS[target]:
        steps.append(TARGETS[target])
    return steps


def artifacts(root, target):
    base = root/"build"
    if target=="checks":
        paths = [root/"coverage"/"lcov.info"]
    elif target in ("web","wasm"):
        paths = list((base/"web").rglob("*"))
    elif target=="apk":
        paths = [base/"app"/"outputs"/"flutter-apk"/"app-debug.apk"]
    else:
        paths = list((base/target).rglob("*"))
    found = {}
    for p in paths:
        if not p.is_file():
            continue
        if p.is_symlink() or not p.resolve().is_relative_to(root):
            raise ValueError("Linked output")
        found[p.relative_to(root).as_posix()] = dict(sha256=sha(p),bytes=p.stat().st_size)
    if target in ("web","wasm"):
        required = {"build/web/index.html","build/web/flutter_bootstrap.js",
                    "build/web/main.dart.wasm" if target=="wasm" else "build/web/main.dart.js"}
        if not required<=found.keys():
            raise ValueError("Web output incomplete")
    if target=="windows" and not any(k.endswith(".exe") and "/runner/Release/" in k for k in found):
        raise ValueError("Windows program is missing")
    if target in ("ios","macos") and not any(".app/" in k and k.endswith("Info.plist") for k in found):
        raise ValueError("App bundle missing")
    if target=="linux" and not any("/bundle/" in k and k.endswith("/data/icudtl.dat") for k in found):
        raise ValueError("Linux bundle missing")
    if not found:
        raise ValueError("Issuance missing")
    return found


def run(repo, commit, sdk, package=".", target="checks", integration=None, timeout=600):
    binary = Path(sdk).resolve(strict=True)
    package = Path(package)
    if package.is_absolute() or package.drive or ".." in package.parts or not 1<=timeout<=3600:
        raise ValueError("Package or time limit")
    commands = plan(target,integration)
    result = dict(commit=commit,target=target,package=package.as_posix(),host=platform.system(),
                  launcherSha256=sha(binary),steps=[],passed=False)
    with local_copy(repo,commit,[commit]) as clone:
        cwd = (clone/package).resolve(strict=True)
        if not cwd.is_relative_to(clone.resolve()) or not (cwd/"pubspec.yaml").is_file():
            raise ValueError("Package missing")
        if any(p.is_symlink() or getattr(p,"is_junction",lambda:False)() for p in clone.rglob("*")):
            raise ValueError("Linked checkout")
        if any((cwd/p).exists() for p in ("build","coverage",".dart_tool")):
            raise ValueError("Output directories already versioned")
        for args in commands:
            step = command(binary,args,cwd,timeout)
            result["steps"].append(step)
            if step["exit"]!=0:
                return result
        lock = cwd/"pubspec.lock"
        if lock.is_file() and not lock.is_symlink():
            result["lockSha256"] = sha(lock)
        result["artifacts"] = artifacts(cwd,target)
        result["passed"] = True
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo")
    parser.add_argument("commit")
    parser.add_argument("sdk",help="Local Flutter starter, e.g. B. /opt/flutter/bin/flutter")
    parser.add_argument("--target",choices=TARGETS,default="checks")
    parser.add_argument("--package",default=".")
    parser.add_argument("--integration",help="Device identifier for integration testing")
    parser.add_argument("--timeout",type=int,default=600)
    try:
        result = run(**vars(parser.parse_args()))
    except (OSError,ValueError,subprocess.SubprocessError) as exc:
        parser.error(str(exc))
    print(json.dumps(result,sort_keys=True,indent=2))
    return 0 if result["passed"] else 1


if __name__=="__main__":
    raise SystemExit(main())
