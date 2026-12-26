"""One chronological view of local CLI reports for the dashboard and terminal."""
import argparse
import hashlib
from collections import Counter
from datetime import datetime, timedelta, timezone
from heapq import nlargest
import json
import math
from pathlib import Path
import re
import time

STATES = {"passed", "failed", "blocked", "cancelled", "timeout", "repaired"}
DIAGNOSES = {"coverage", "format", "analysis", "test", "build", "dependencies",
             "unknown", "timeout", "cancelled", "blocked"}


def summarize(data):
    if (not re.fullmatch(r"[a-z0-9][a-z0-9-]*", data["project"])
            or data["status"] not in STATES or not isinstance(data.get("steps", []), list)):
        raise ValueError("Invalid reporting format")
    head = data.get("head", "")
    if not isinstance(head, str) or not re.fullmatch("[0-9a-f]{0,64}", head):
        raise ValueError("Invalid SHA")
    stamp = datetime.fromisoformat(data["recordedAt"])
    if stamp.tzinfo is None:
        raise ValueError("Time zone missing")
    stamp = stamp.astimezone(timezone.utc)
    steps = []
    for step in data.get("steps", []):
        argv = step.get("argv", [])
        # Never expose absolute paths, arbitrary arguments or raw logs.
        if not isinstance(argv, list) or not all(isinstance(arg, str) for arg in argv):
            raise ValueError("Invalid command data")
        name = argv[0] if argv and argv[0] in ("flutter", "dart") else "check"
        if len(argv) > 1 and argv[1] in ("test", "format", "pub", "analyze"):
            name += " " + argv[1]
        elif len(argv) > 2 and argv[1] == "-m":
            name = argv[2] if argv[2] in ("scripts.sync", "scripts.knowledge", "unittest") else "module"
        if step["status"] not in STATES | {"skipped"}:
            raise ValueError("Invalid step")
        item = {"name": name, "status": step["status"]}
        seconds = step.get("seconds")
        if type(seconds) in (float, int) and math.isfinite(seconds) and 0 <= seconds < 86400:
            item["seconds"] = seconds
        if type(step.get("exit_code")) is int:
            item["exitCode"] = step["exit_code"]
        steps.append(item)

    row = {"project": data["project"], "status": data["status"], "head": head,
           "recordedAt": stamp.isoformat(), "steps": steps}
    if data.get("diagnosis") in DIAGNOSES:
        row["diagnosis"] = data["diagnosis"]
    executed = [s for s in steps if s["status"] != "skipped"]
    if executed and all("seconds" in s for s in executed):
        row["seconds"] = round(sum(s["seconds"] for s in executed), 3)
    cov = data.get("coverage")
    if isinstance(cov, dict):
        hit, total, minimum = (cov.get(k) for k in ("covered", "total", "minimum"))
        if (all(type(v) is int for v in (hit, total, minimum))
                and 0 <= hit <= total and total > 0 and 0 <= minimum <= 100):
            row["coverage"] = {"covered": hit, "total": total, "minimum": minimum,
                               "percent": round(100 * hit / total, 2)}
    return stamp, row


def entries(folder, seen=None):
    for path in folder.glob("*.json"):
        if seen is not None and path in seen:
            continue
        try:
            if path.is_symlink() or not path.is_file() or path.stat().st_size > 2_000_000:
                continue
            stamp, row = summarize(json.loads(path.read_text(encoding="utf-8")))
            yield stamp, path, row
        except (ValueError, KeyError, TypeError, OSError, AttributeError, RecursionError, OverflowError):
            continue


def reports(folder):
    result = []
    for stamp, path, row in nlargest(100, entries(folder)):
        identity = f"{path.name}|{stamp.isoformat()}"
        row["runId"] = hashlib.sha256(identity.encode()).hexdigest()[:24]
        row["recordedAt"] = stamp.strftime("%Y-%m-%d %H:%M:%S UTC")
        row["head"] = row["head"][:12] or "—"
        result.append(row)
    return result


def cli_rows(folder, project=None, status=None, seen=None):
    for stamp, path, row in entries(folder, seen):
        if project and row["project"] != project or status and row["status"] != status:
            continue
        yield stamp, path, {**row, "file": str(path)}


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("command", choices=["status", "logs", "report"])
    parser.add_argument("folder", type=Path)
    parser.add_argument("--project")
    parser.add_argument("--status", choices=sorted(STATES))
    parser.add_argument("--last")
    parser.add_argument("--follow", action="store_true")
    args = parser.parse_args()
    if args.follow and args.command != "logs":
        parser.error("--Follow only for logs")
    if args.last is not None and (args.command != "report" or not re.fullmatch("[1-9][0-9]{0,3}d", args.last)):
        parser.error("--load only for report, z. B. 7d")
    seen = set()
    while True:
        rows = cli_rows(args.folder, args.project, args.status, seen)
        if args.follow:
            for _, path, row in sorted(rows):
                print(json.dumps(row), flush=True)
                seen.add(path)
            time.sleep(1)
            continue
        if args.command == "report":
            days = int((args.last or "30d")[:-1])
            start = datetime.now(timezone.utc) - timedelta(days=days)
            counts = Counter(row["status"] for stamp, _, row in rows if stamp >= start)
            print(json.dumps({"days": days, "runs": sum(counts.values()), "counts": counts}))
        else:
            ordered = nlargest(1, rows) if args.command == "status" else sorted(rows, reverse=True)
            print(json.dumps([row for _, _, row in ordered], indent=2))
        return


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
