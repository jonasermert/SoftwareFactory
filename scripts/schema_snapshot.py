"""Read schema metadata from local SQLite or Drift databases."""
import argparse
from contextlib import closing
import hashlib
import json
from pathlib import Path
import re
import sqlite3

from scripts.desktop_storage import readonly


def digest(record):
    return hashlib.sha256(json.dumps(record, sort_keys=True, separators=(",",":")).encode()).hexdigest()


def snapshot(path):
    with closing(readonly(path)) as db:
        version = db.execute("PRAGMA user_version").fetchone()[0]
        rows = db.execute("SELECT type,name,sql FROM sqlite_master WHERE type IN ('table','index') "
                          "AND sql IS NOT NULL AND substr(name,1,7) != 'sqlite_' ORDER BY type,name")
        objects = {kind+":"+name:sql for kind,name,sql in rows}
    return dict(version=version,objects=objects)


def compare(before,after):
    a,b=before["objects"],after["objects"]
    return dict(before=digest(before),after=digest(after),versions=[before["version"],after["version"]],
                added=sorted(b.keys()-a.keys()),removed=sorted(a.keys()-b.keys()),
                changed=sorted(k for k in a.keys() & b.keys() if a[k]!=b[k]))


def evidence(schema, fixture, platforms, checks):
    if not re.fullmatch("[0-9a-f]{64}",fixture) or not platforms or len(set(platforms))!=len(platforms):
        raise ValueError("fixture or platform")
    sha=digest(schema)
    results={}
    for platform in platforms:
        matches=[row for row in checks if row["platform"]==platform and row["fixture"]==fixture
                 and row["schema"]==sha and row["source"]==schema["version"]]
        if len(matches)!=1:
            results[platform]=dict(passed=False,reason="missing or ambiguous")
            continue
        row=matches[0]
        if type(row["ms"]) is not int or row["ms"]<0:
            raise ValueError("duration")
        results[platform]=dict(ms=row["ms"],data=row["data"],rollback=row["rollback"],
                               passed=row["data"] is True and row["rollback"] is True)
    return dict(schema=sha,fixture=fixture,source=schema["version"],platforms=results)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("database",type=Path)
    try:
        print(json.dumps(snapshot(parser.parse_args().database),indent=2))
    except (OSError,sqlite3.Error):
        parser.error("Check SQLite file")
