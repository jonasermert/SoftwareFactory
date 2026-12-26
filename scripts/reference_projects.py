"""Inspect a local Flutter commit or explicitly check a pinned pilot plan."""
import argparse
import json
from pathlib import Path
import re

from scripts.access import Denied
from scripts.desktop_checkouts import git, inspect
from scripts.extensions.common import tree, manifest
from scripts.github_api import Problem
from scripts.policy import ROOT
from scripts.projects import registry

ROLES = ("app", "package", "monorepo", "windows")
DEFAULT = ROOT / "config/reference-projects.json"


def present(value):
    return isinstance(value, str) and 0 < len(value.strip()) <= 160 and value.isprintable()


def review(plan):
    """Report gaps without including owner names, approval references or fixture details."""
    if not isinstance(plan, dict) or set(plan) != set(ROLES):
        raise ValueError("Specify exactly app, package, monorepo and windows.")
    gaps = []
    owners, projects = set(), set()
    for role in ROLES:
        row = plan[role]
        if not isinstance(row, dict):
            raise ValueError(f"{role} Needs an object.")
        for field, seen in (("project", projects), ("owner", owners)):
            value = row.get(field)
            if not present(value):
                gaps.append(f"{role}.{field} missing")
            elif value.strip().casefold() in seen:
                gaps.append(f"{role}.{field} duplicate")
            else:
                seen.add(value.strip().casefold())
        if row.get("dataset") not in ("synthetic", "approved"):
            gaps.append(f"{role}.dataset unclear")
        if not present(row.get("fixture")):
            gaps.append(f"{role}.fixture missing")
        if row.get("dataset") == "approved" and not present(row.get("approval")):
            gaps.append(f"{role}.approval missing")
    return gaps


def verify_app(row, root, projects):
    key, expected = row.get("project"), row.get("commit")
    if not present(key) or projects.get(key, {}).get("type") != "flutter-app":
        raise ValueError("Registered Flutter App Required.")
    if not isinstance(expected, str) or not re.fullmatch("[a-f0-9]{40}", expected):
        raise ValueError("Full commit SHA required.")
    current = inspect(root.resolve(), projects, expected=key)
    blockers = []
    if current["commit"] != expected:
        blockers.append("Deviating Commit")
    if current["changes"]:
        blockers.append("Local changes")
    return dict(project=key, expected=expected, actual=current["commit"], blockers=blockers)


def unique_fields(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError("Double JSON key.")
    return result


def local_app(root, member="."):
    """Read only the selected Git manifest. Never use pilot approvals here."""
    if member != "." and (not re.fullmatch(r"[a-zA-Z0-9_./ -]+", member)
                          or any(p in ("", ".", "..") for p in member.split("/"))):
        raise ValueError("Specify relative packet folders.")
    head = git(root, "rev-parse", "--verify", "HEAD^{commit}")
    index = tree(root, head)
    path = "pubspec.yaml" if member == "." else member + "/pubspec.yaml"
    spec = manifest(root, index, path)
    name = spec.get("name")
    deps = spec.get("dependencies")
    flutter = deps.get("flutter") if isinstance(deps, dict) else None
    if (not isinstance(name, str) or not re.fullmatch(r"[a-z][a-z0-9_]*", name)
            or not isinstance(flutter, dict) or flutter.get("sdk") != "flutter"):
        raise ValueError("Flutter package with valid name required.")
    return dict(mode="local", package=name, directory=member, commit=head,
                manifest=index[path]["oid"], release=None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plan", type=Path, help="Explicit four-project pilot")
    parser.add_argument("--app", type=Path, help="Local Flutter checkout")
    parser.add_argument("--member", help="Packet folder relative to the Git trunk")
    args = parser.parse_args()
    if args.member is not None and (not args.app or args.plan):
        parser.error("--member requires --app without --plan")
    try:
        if args.app and not args.plan:
            print(json.dumps(local_app(args.app.resolve(), args.member or "."), indent=2))
            return 0
        plan = json.loads((args.plan or DEFAULT).read_text(encoding="utf-8"), object_pairs_hook=unique_fields)
        result = dict(gaps=review(plan), app=None, release=None)
        if args.app:
            result["app"] = verify_app(plan["app"], args.app, registry())
    except (OSError, Denied, Problem, ValueError, RecursionError, RuntimeError) as exc:
        parser.error(str(exc) if type(exc) is ValueError else "Plan or checkout not readable.")
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return int(bool(result["gaps"] or not result["app"] or result["app"]["blockers"]))


if __name__ == "__main__":
    raise SystemExit(main())
