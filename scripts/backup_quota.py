"""Plan retention without deleting or modifying backups."""
import argparse
from contextlib import closing
import json
from pathlib import Path
import sqlite3

from scripts.desktop_storage import files, readonly, check_db, checksum, expected


def plan(state, budget):
    if type(budget) is not int or budget < 0:
        raise ValueError("budget")
    total = 0
    protected = None
    eligible = []
    for path in files(state):
        manifest = path.with_suffix(".sha256")
        size = path.stat().st_size
        if manifest.is_file() and not manifest.is_symlink():
            size += manifest.stat().st_size
        total += size
        if not path.name.startswith("daily-"):
            continue
        try:
            if expected(path) != checksum(path):
                continue
            with closing(readonly(path)) as db:
                check_db(db)
                if db.execute("PRAGMA user_version").fetchone()[0] != 1:
                    continue
                db.execute("SELECT id FROM tasks LIMIT 1")
                db.execute("SELECT id FROM task_events LIMIT 1")
        except (ValueError, sqlite3.Error, OSError):
            continue
        if protected is None:
            protected = path.name
        else:
            eligible.append((path.name, size))
    candidates = []
    remaining = total
    for name, size in reversed(eligible):
        if remaining <= budget:
            break
        candidates.append(name)
        remaining -= size
    return dict(totalBytes=total, keep=protected, candidates=candidates,
                projectedBytes=remaining, shortfall=max(0, remaining-budget))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profile", type=Path)
    parser.add_argument("bytes", type=int)
    args = parser.parse_args()
    if not (args.profile / "backups").is_dir():
        parser.error("Safety folder missing")
    try:
        print(json.dumps(plan(args.profile, args.bytes), indent=2))
    except (ValueError, OSError):
        parser.error("Check profile and budget")
