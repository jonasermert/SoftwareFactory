"""Cross-check exported results before a manual reference review."""
import argparse
import json
from pathlib import Path
from scripts.reference_projects import ROLES, unique_fields
from scripts.reference_run import SCHEMA
from scripts.cli_contract import SCHEMA as CLI


def assess(hosts, setup, terminal, builds):
    missing = []
    a, b = hosts
    if not a["host"].strip() or not b["host"].strip() or a["host"].casefold() == b["host"].casefold():
        missing.append("Hosts not separate")
    for host in hosts:
        if host["schema"] != SCHEMA or host["gaps"] != [] or set(host["rows"]) != set(ROLES):
            missing.append("Reference plan incomplete")
    for role in ROLES:
        x, y = a["rows"][role], b["rows"][role]
        if (any(x[k] != y[k] or not x[k] for k in ("project", "source", "fixture", "sdk"))
                or any(not v for v in x["sdk"].values()) or x["blockers"] != [] or y["blockers"] != []):
            missing.append("Derogation · " + role)
    if {s["host"] for s in setup} != {"server", "windows"}:
        missing.append("Establishment report missing")
    for s in setup:
        if (s["schema"] != "softwarefactory.setup.v1" or
                not {"profile", "board", "reports"} <= {r["id"] for r in s["checks"]} or
                any(r["state"] != "ok" for r in s["checks"] + s.get("browser", []))):
            missing.append("Checking the equipment")
    if set(terminal) != {"cli", "web", "windows"}:
        missing.append("CLI comparison incomplete")
    else:
        first = terminal["cli"]
        if first["schema"] != CLI or first["code"] != 0 or any(
                first[k] != item[k] for item in terminal.values()
                for k in ("project", "arguments", "effect", "code", "schema", "hint")):
            missing.append("CLI-Diagnose different")
    if (len(builds) != 2 or len({r["sdk"]["flutter"] for r in builds}) != 2 or
            any(r["step"] != "build" or type(r["code"]) is not int or r["code"] != 0 for r in builds)):
        missing.append("Two different successful builds required")
    return dict(blockers=missing, release=None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    try:
        result = assess(**json.loads(args.report.read_text(encoding="utf-8"), object_pairs_hook=unique_fields))
    except (ValueError, KeyError, TypeError, AttributeError, OSError, RecursionError):
        parser.error("Reviewing the reporting structure")
    print(json.dumps(result, ensure_ascii=False))
    return int(bool(result["blockers"]))


if __name__ == "__main__":
    raise SystemExit(main())
