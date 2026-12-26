"""Prepare a local release bundle from a verified checkout. Never publish."""
import argparse
import difflib
import json
from pathlib import Path
import re
import subprocess
import sys
import yaml

from scripts.projects import git, identify, registry

VERSION = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\+(0|[1-9][0-9]*))?")
FEATURE = re.compile(r"^feat(?:\([^)]+\))?:")
BREAKING = re.compile(r"^[a-z]+(?:\([^)]+\))?!:|^BREAKING[ -]CHANGE:", re.M)


def bump(version, messages):
    parsed = VERSION.fullmatch(version)
    if not parsed:
        raise ValueError("Stable version X.Y.Z or X.Y.Z+N expected")
    major, minor, patch = map(int, parsed.groups()[:3])
    if any(BREAKING.search(m) for m in messages):
        result = f"{major + 1}.0.0"
    elif any(FEATURE.match(m) for m in messages):
        result = f"{major}.{minor + 1}.0"
    else:
        result = f"{major}.{minor}.{patch + 1}"
    if parsed[4] is not None:
        result += f"+{int(parsed[4]) + 1}"
    return result


def require_evidence(report, key, identity):
    if not isinstance(report, dict):
        raise ValueError("JSON object required as test report")
    for name, value in (("project", key), ("repository", identity["repository"]),
                        ("head", identity["head"]), ("status", "passed")):
        if report.get(name) != value:
            raise ValueError(f"Test report does not conform: {name}")
    steps = report.get("steps")
    if (not isinstance(steps, list) or not steps or any(
            not isinstance(s, dict) or s.get("status") != "passed"
            or type(s.get("exit_code")) is not int or s["exit_code"] != 0
            or not isinstance(s.get("argv"), list) or not s["argv"]
            or not all(isinstance(arg, str) for arg in s["argv"]) for s in steps)):
        raise ValueError("Full successful test run required")
    # Extra suites may be inserted before the default coverage check.
    from scripts.quality import plan
    required = iter(plan(key))
    pending = next(required, None)
    for step in steps:
        if pending is None:
            break
        folder, expected = pending
        actual = step.get("argv", [])
        if identity["type"] == "warp-factory":
            # Virtual environments can live at different paths.
            if not re.fullmatch(r"python(?:3(?:\.\d+)?)?(?:\.exe)?", Path(actual[0]).name):
                raise ValueError("Unexpected Python interpreter")
            actual, expected = actual[1:], expected[1:]
        if step.get("cwd") == folder and actual == expected:
            pending = next(required, None)
    if pending is not None:
        raise ValueError("Mandatory steps are missing or have the wrong order")
    if identity["type"].startswith("flutter-"):
        summary = report.get("coverage")
        if not isinstance(summary, dict) or summary.get("passed") is not True:
            raise ValueError("Successful Flutter Coverage Missing")
        covered, total, minimum = (summary.get(k) for k in ("covered", "total", "minimum"))
        requested = report.get("minimum")
        if requested is None:
            requested = 0
        if (any(type(n) is not int for n in (covered, total, minimum, requested))
                or not 0 <= covered <= total or total <= 0 or not 0 <= minimum <= 100
                or minimum != requested or covered * 100 < minimum * total):
            raise ValueError("Coverage counter or minimum value contradictory")


def prepare(key, root, base, current, report):
    identity = identify(key, root)
    head = identity["head"]
    if git(root, "status", "--porcelain"):
        raise ValueError("Working Directory is not clean")
    require_evidence(report, key, identity)
    start = git(root, "rev-parse", "--verify", "--end-of-options", base + "^{commit}")
    if start == head or git(root, "merge-base", start, head) != start:
        raise ValueError("Base must be a real ancestor of HEAD")
    span = f"{start}..{head}"
    messages = [m.strip() for m in git(root, "log", "--format=%B%x00", span).split("\0") if m.strip()]
    paths = git(root, "diff", "--name-status", start, head).splitlines()
    if not paths or not messages:
        raise ValueError("No changes since the base")
    patch = ""
    if identity["type"] != "warp-factory":
        manifest = (Path(identity.get("directory", ".")) / "pubspec.yaml").as_posix()
        original = git(root, "show", head + ":" + manifest) + "\n"
        found = str(yaml.safe_load(original).get("version", ""))
        if current and current != found:
            raise ValueError("Version contradicts the manifest")
        current = found
    if not current:
        raise ValueError("Specify --current X.Y.Z for the factory")
    version = bump(current, messages)
    if identity["type"] != "warp-factory":
        changed, count = re.subn(r"(?m)^version:[ \t]*['\"]?" + re.escape(current)
                                 + r"['\"]?([ \t]*(?:#.*)?)$", rf"version: {version}\g<1>", original)
        if count != 1:
            raise ValueError("Version in the manifest not clear")
        patch = "".join(difflib.unified_diff(original.splitlines(True), changed.splitlines(True),
                                             "a/" + manifest, "b/" + manifest))
    if git(root, "rev-parse", "HEAD") != head or git(root, "status", "--porcelain"):
        raise ValueError("Checkout has changed during preparation")
    changes = "\n".join("- " + m.splitlines()[0] for m in messages)
    migration = ("Incompatible change detected. Complete migration before release."
                 if any(BREAKING.search(m) for m in messages) else
                 "Check compatibility manually using the diff.")
    notes = f"# {key} {version} · Draft\n\n{changes}\n\n{migration}\n\nRevision `{head}`"
    return {"status": "draft", "project": key, "repository": identity["repository"],
            "base": start, "head": head, "version": version, "paths": paths,
            "checks": len(report["steps"]), "notes": notes,
            "changelog": f"## {version}\n\n{changes}\n",
            "readme": f"Version in preparation **{version}** · {len(paths)} Changed paths\n\n{changes}",
            "manifest_patch": patch,
            "pr_title": f"chore: ready {key} {version} before",
            "pr_body": notes + "\n\n- [ ] Checking Changes and Migration\n- [ ] Re-test the changed status\n- [ ] Release separately"}


def export(bundle, folder):
    folder.mkdir(exist_ok=False)
    files = {"RELEASE.md": "notes", "CHANGELOG.fragment.md": "changelog",
             "README.fragment.md": "readme", "PULL_REQUEST.md": "pr_body",
             "pubspec.patch": "manifest_patch"}
    for name, field in files.items():
        if bundle[field]:
            (folder / name).write_text(bundle[field], encoding="utf-8")
    (folder / "release.json").write_text(json.dumps(bundle, indent=2, ensure_ascii=False))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", choices=registry())
    parser.add_argument("checkout", type=Path)
    parser.add_argument("--base", required=True)
    parser.add_argument("--current")
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    try:
        root = args.checkout.resolve()
        bundle = prepare(args.project, root, args.base, args.current,
                         json.loads(args.report.read_text()))
        if args.out:
            if args.out.resolve().is_relative_to(root):
                raise ValueError("Select export folders outside the target project")
            export(bundle, args.out)
        print(json.dumps(bundle, indent=2, ensure_ascii=False))
    except (ValueError, OSError, TypeError, AttributeError, yaml.YAMLError,
            subprocess.CalledProcessError) as error:
        print(f"Release blocked: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
