"""Record and compare offline reference preflights. No builds or release decisions."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import platform
import re
import time

import yaml

from scripts.github_api import Problem
from scripts.reference_projects import ROLES, review, unique_fields, verify_app
from scripts.reference_sources import ARCHIVE, DIGEST, check_archive, check_tree, pins
from scripts.projects import registry

SCHEMA = "reference-preflight/1"


def load(path):
    if path.stat().st_size > 65536:
        raise ValueError("JSON too big")
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_fields)


def sdk_versions(root):
    try:
        version = load(root / "bin/cache/flutter.version.json")
    except (OSError, ValueError, RecursionError):
        version = {}
    if not isinstance(version, dict):
        version = {}
    result = {}
    for tool, field in (("flutter", "frameworkVersion"), ("dart", "dartSdkVersion")):
        value = version.get(field)
        result[tool] = value if isinstance(value, str) and re.fullmatch(
            r"[0-9]+\.[0-9]+\.[0-9]+[a-zA-Z0-9.+-]{0,80}", value) else None
    windows = platform.system() == "Windows"
    if not (root / "bin" / ("flutter.bat" if windows else "flutter")).is_file():
        result["flutter"] = None
    if not (root / "bin/cache/dart-sdk/bin" / ("dart.exe" if windows else "dart")).is_file():
        result["dart"] = None
    return result


def probe(role, root, row):
    if not root.is_dir():
        return ["Folders missing"]
    try:
        if role == "package":
            check_archive(root / ARCHIVE)
        elif role == "app":
            return verify_app(row, root, registry())["blockers"]
        else:
            check_tree(root, role, row["commit"])
    except (OSError, Problem, ValueError, RuntimeError, yaml.YAMLError):
        return ["Source missing or deviating"]
    return []


def capture(host, roots, sdk, plan):
    if not re.fullmatch(r"[a-zA-Z0-9_-]{1,32}", host):
        raise ValueError("Short host abbreviation required")
    gaps = review(plan)
    versions = sdk_versions(sdk)
    rows = {}
    for role, row in pins().items():
        if any(plan[role].get(k) != row.get(k) for k in ("project", "commit")):
            raise ValueError("Project or commit deviates from the reference plan")
        start = time.perf_counter_ns()
        blockers = probe(role, roots[role], row)
        elapsed = (time.perf_counter_ns() - start) // 1000
        tools = ("dart",) if role == "package" else ("dart", "flutter")
        required = {name: versions[name] for name in tools}
        blockers.extend(name + " missing" for name in tools if not required[name])
        if role == "windows" and platform.system() != "Windows":
            blockers.append("Windows missing")
        fixture = [plan[role].get(k) for k in ("dataset", "fixture", "approval")]
        rows[role] = dict(project=row["project"], source=row.get("commit", DIGEST),
                          fixture=hashlib.sha256(json.dumps(fixture).encode()).hexdigest(),
                          sdk=required, elapsed_us=elapsed, blockers=blockers)
    return dict(schema=SCHEMA, host=host, os=platform.system(), version=platform.release(),
                arch=platform.machine(), python=platform.python_version(),
                timestamp=datetime.now(timezone.utc).isoformat(), gaps=gaps, rows=rows)


def compare(old, new, plan):
    if not isinstance(old, dict) or old.get("schema") != SCHEMA or not isinstance(
            old.get("host"), str) or not old["host"].strip():
        raise ValueError("Invalid baseline measurement")
    if old["host"].casefold() == new["host"].casefold():
        raise ValueError("Other host abbreviations required")
    if not isinstance(old.get("rows"), dict) or set(old["rows"]) != set(ROLES):
        raise ValueError("Incomplete baseline measurement")
    result = {}
    for role, current in new["rows"].items():
        before = old["rows"][role]
        if (not isinstance(before, dict) or set(before) != set(current)
                or type(before["elapsed_us"]) is not int or before["elapsed_us"] < 0
                or not isinstance(before["blockers"], list)):
            raise ValueError("Invalid series of measurements")
        changed = [key for key in ("project", "source", "fixture", "sdk", "blockers")
                   if before[key] != current[key]]
        result[role] = dict(changed=changed, baseline_blocked=bool(before["blockers"]),
                            delta_us=current["elapsed_us"] - before["elapsed_us"],
                            owner=plan[role].get("owner"))
    return dict(environment=[key for key in ("os", "version", "arch", "python")
                             if old.get(key) != new[key]], rows=result,
                baseline_gaps=old.get("gaps") != [])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for role in ROLES:
        parser.add_argument("--" + role, type=Path, required=True)
    parser.add_argument("--sdk", type=Path, required=True)
    parser.add_argument("--host", required=True)
    parser.add_argument("--plan", type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    try:
        plan = load(args.plan) if args.plan else pins()
        report = capture(args.host, vars(args), args.sdk, plan)
        blocked = bool(report["gaps"] or any(r["blockers"] for r in report["rows"].values()))
        if args.baseline:
            diff = compare(load(args.baseline), report, plan)
            report["comparison"] = diff
            blocked |= diff["baseline_gaps"] or any(
                row["changed"] or row["baseline_blocked"] for row in diff["rows"].values())
        with args.out.open("x", encoding="utf-8") as file:
            json.dump(report, file, ensure_ascii=False, indent=2)
            file.write("\n")
    except (OSError, ValueError, RecursionError) as exc:
        parser.error(str(exc))
    return int(blocked)


if __name__ == "__main__":
    raise SystemExit(main())
