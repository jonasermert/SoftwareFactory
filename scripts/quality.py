"""Plan or run fixed local checks in a trusted, explicitly selected checkout."""
import argparse
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time
import re
import yaml

from scripts.evidence import coverage_file, coverage_matches, measure_coverage, select_tests, stamp
from scripts.repair import diagnose, repair_format
from scripts.policy import settings
from scripts.projects import git, inspect, identify, package_root, project, registry


def commands(kind):
    if kind == "warp-factory":
        return [(".", [sys.executable, "-m", "scripts.sync"]),
                (".", [sys.executable, "-m", "scripts.knowledge", "audit"]),
                (".", [sys.executable, "-m", "scripts.knowledge", "sync"]),
                (".", [sys.executable, "-m", "unittest", "discover", "-s", "tests"])]
    sdk = kind.split("-")[0]
    if sdk not in ("dart", "flutter"):
        raise ValueError("Unknown SDK")
    return [(".", [sdk, "--version"]), (".", [sdk, "pub", "get"]),
            (".", ["dart", "format", "--output=none", "--set-exit-if-changed", "."]),
            (".", [sdk, "analyze", "--fatal-infos"]),
            (".", [sdk, "test"] + (["--coverage"] if sdk == "flutter" else []))]


def execute(args, cwd, seconds):
    process = subprocess.Popen(args, cwd=cwd, stdin=subprocess.DEVNULL,
                               stdout=sys.stderr, start_new_session=os.name != 'nt')
    try:
        return process.wait(timeout=seconds)
    except (subprocess.TimeoutExpired, KeyboardInterrupt):
        try:
            if os.name == "nt":
                try:
                    subprocess.run(["taskkill.exe", "/T", "/F", "/PID", str(process.pid)],
                                   timeout=5, capture_output=True)
                except (OSError, subprocess.TimeoutExpired):
                    pass
                if process.poll() is None:
                    process.kill()
            else:
                os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.wait()
        raise


def plan(key, package_preview=False):
    return profile_plan(key, project(key), package_preview)


def profile_plan(key, item, package_preview=False):
    steps = commands(item["type"])
    if item.get("test_example") is True:
        steps.insert(2, ("example", ["flutter", "pub", "get"]))
        steps.append(("example", ["flutter", "test"]))
    focused = item.get("focused_tests", [])
    if focused:
        if not isinstance(focused, list) or not all(
                re.fullmatch(r"test/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+_test\.dart", p)
                for p in focused):
            raise ValueError("Invalid test pathways")
        steps.insert(-1, (".", [item["type"].split("-")[0], "test", *focused]))
    if package_preview:
        if not item["type"].endswith("-package"):
            raise ValueError("Package Preview Requires a Package")
        steps.append((".", [item["type"].split("-")[0], "pub", "publish", "--dry-run"]))
    return [((Path(item.get("directory", ".")) / cwd).as_posix(), argv) for cwd, argv in steps]


def local_profile(root, member="."):
    """Read one explicitly chosen Flutter package. No remote or registry required."""
    base = root.resolve(strict=True)
    if not base.is_dir() or not member or Path(member).is_absolute() or ".." in Path(member).parts:
        raise ValueError("Specify relative packet folders")
    folder = package_root(base, {"directory":member})
    manifest = folder / "pubspec.yaml"
    if manifest.is_symlink() or not manifest.is_file() or manifest.stat().st_size > 262144:
        raise ValueError("Local pubspec.yaml Absent or inadmissible")
    spec = yaml.safe_load(manifest.read_text(encoding="utf-8"))
    if not isinstance(spec, dict) or not isinstance(spec.get("name"), str) or not re.fullmatch("[a-z][a-z0-9_]*", spec["name"]):
        raise ValueError("Checking the package name")
    deps = spec.get("dependencies")
    if not isinstance(deps, dict) or not isinstance(deps.get("flutter"), dict) or deps["flutter"].get("sdk") != "flutter":
        raise ValueError("Flutter SDK dependency missing")
    app = (folder/"lib/main.dart").is_file()
    example = folder/"example"
    return dict(name=spec["name"], directory=folder.relative_to(base).as_posix(),
                type="flutter-app" if app else "flutter-package",
                test_example=not app and not example.is_symlink()
                and (example/"pubspec.yaml").is_file() and (example/"test").is_dir())


def check(key, root, run=False, executor=execute, minutes=None, package_preview=False,
          suites=(), device=None, minimum=None, repair=False, member="."):
    root = root.resolve()
    if key is None:
        profile = local_profile(root, member)
        key = profile["name"]
        identity = dict(inspect(root, profile), local=True, head=None)
        if run:
            if Path(git(root, "rev-parse", "--show-toplevel")).resolve() != root:
                raise ValueError("Checkout root required")
            identity["head"] = git(root, "rev-parse", "HEAD")
    else:
        if member != ".":
            raise ValueError("Registered projects use their stored package folder")
        identity = identify(key, root)
        profile = project(key)
    package = package_root(root, profile)
    folder = profile.get("directory", ".")
    flutter = profile["type"].startswith("flutter-")
    if (suites or minimum is not None or device) and not flutter:
        raise ValueError("Advanced Flutter control tests require a Flutter target")
    if minimum is not None and (type(minimum) is not int or not 0 <= minimum <= 100):
        raise ValueError("Coverage boundary outside 0 until 100")
    if repair and (not run or profile["type"] == "warp-factory"):
        raise ValueError("Format repair requires --run and a Dart or Flutter project")
    commands_to_run = profile_plan(key, profile, package_preview)
    if suites:
        index = commands_to_run.index((folder, ["flutter", "test", "--coverage"]))
        commands_to_run[index:index] = [(folder, argv) for _, argv in select_tests(package, suites, device)]
    steps = [{"cwd": cwd, "argv": args, "status": "skipped"} for cwd, args in commands_to_run]
    report = {**identity, "project": key, "status": "planned", "steps": steps,
              "minimum": minimum, "repairs": []}
    if not run:
        return report
    if git(root, "status", "--porcelain", "--untracked-files=normal"):
        raise ValueError("Use a clean checkout for a reproducible run")
    deadline = time.monotonic() + 60 * (minutes if minutes is not None else settings()["timeout_minutes"])
    measured = None
    for step in steps:
        started = time.monotonic()
        try:
            directory = (root / step["cwd"]).resolve()
            if not directory.is_relative_to(package) or not directory.is_dir():
                raise ValueError("Invalid test list")
            if started >= deadline:
                raise subprocess.TimeoutExpired(step["argv"], 0)
            args = step["argv"]
            collect = "--coverage" in args
            if collect:
                previous = stamp(coverage_file(package))
            code = executor(args, directory, deadline - started)
            if code == 1 and repair and args[:2] == ["dart", "format"]:
                step["initial_exit"] = code
                code = repair_format(package, args, executor, deadline,
                                     settings()["max_repair_attempts"], report["repairs"])
            if collect and code == 0:
                report["coverage"], measured = measure_coverage(package, previous, minimum or 0)
                if not report["coverage"]["passed"]:
                    step.update(status="failed", exit_code=0, reason="Coverage below minimum")
                    step["seconds"] = round(time.monotonic() - started, 3)
                    report.update(status="failed", diagnosis="coverage",
                                  advice="Complete and re-check missing test cases.")
                    return report
            step.update(exit_code=code, status="passed" if code == 0 else "failed")
        except subprocess.TimeoutExpired:
            step["status"] = "timeout"
        except KeyboardInterrupt:
            step["status"] = "cancelled"
        except (OSError, ValueError, yaml.YAMLError, subprocess.CalledProcessError) as error:
            step.update(status="blocked", reason=str(error))
        step["seconds"] = round(time.monotonic() - started, 3)
        if step["status"] != "passed":
            report["diagnosis"], report["advice"] = diagnose(step["argv"], step["status"])
            report["status"] = step["status"]
            if measured is not None and not coverage_matches(package, measured):
                report.pop("coverage")
            return report
    changed = set(git(root, "diff", "--name-only", "HEAD").splitlines())
    allowed = {(Path(folder) / name).as_posix() for name in report["repairs"][0]["files"]} if report["repairs"] else set()
    # A diff against HEAD alone misses new files and staged edits undone on disk.
    untracked = set(git(root, "ls-files", "--others", "--exclude-standard", "-z").split("\0")) - {""}
    if "coverage" in report:
        if not coverage_matches(package, measured):
            report.pop("coverage")
            report.update(status="blocked", reason="LCOV report after measurement modified or not readable")
            return report
        # Only the fresh, parsed report is an expected untracked output.
        untracked.discard((Path(folder) / "coverage/lcov.info").as_posix())
    if git(root, "diff", "--cached", "--name-only", "HEAD"):
        report.update(status="blocked", reason="Git index changed during the test")
    elif untracked:
        report.update(status="blocked", reason="New unversioned files in the checkout")
    elif git(root, "rev-parse", "HEAD") != identity["head"] or changed - allowed:
        report.update(status="blocked", reason="HEAD or versioned files have been modified")
    elif changed:
        report.update(status="repaired", changed=sorted(changed),
                      reason="Check local diff, commit and re-test the new stand")
    else:
        report["status"] = "passed"
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("project", nargs="?", help="Registered profile. Without profile local Flutter test.")
    parser.add_argument("--member", default=".", help="Relative path to the Flutter package")
    parser.add_argument("checkout", type=Path)
    parser.add_argument("--run", action="store_true", help="Start checks in the trustworthy checkout")
    parser.add_argument("--package-preview", action="store_true", help="Append publish --dry-run after file checks")
    parser.add_argument("--suite", action="append", default=[],
                        choices=["golden", "accessibility", "integration"])
    parser.add_argument("--device", help="Isolated device for integration")
    parser.add_argument("--min-coverage", type=int, help="Minimum percentage of rows hit")
    parser.add_argument("--repair-format", action="store_true", help="Expressly allow local format correction")
    args = parser.parse_args()
    try:
        report = check(args.project, args.checkout, args.run, package_preview=args.package_preview,
                       suites=args.suite, device=args.device, minimum=args.min_coverage,
                       repair=args.repair_format, member=args.member)
    except (OSError, ValueError, yaml.YAMLError, subprocess.CalledProcessError) as error:
        report = {"status": "blocked", "reason": str(error)}
    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 0 if report["status"] in ("passed", "planned") else 1


if __name__ == "__main__":
    sys.exit(main())
