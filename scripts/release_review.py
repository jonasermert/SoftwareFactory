"""Audit a supplied platform decision against a candidate. Never issue or publish a release."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re

from scripts.reference_projects import unique_fields


def require(condition):
    if not condition:
        raise ValueError("Check the format of the test report")


def label(value):
    return isinstance(value, str) and value.isprintable() and 0 < len(value.strip()) <= 200


def instant(value):
    stamp = datetime.fromisoformat(value)
    require(stamp.tzinfo is not None)
    return stamp.astimezone(timezone.utc)


def compare_cost(old, current):
    keys = ("workMinutes", "waitMinutes", "reworkMinutes")
    if not old or not current or not label(old.get("sample")) or old["sample"] != current.get("sample"):
        return None
    if any(type(point.get(k)) is not int or point[k] < 0 for point in (old, current) for k in keys):
        return None
    delta = {k:current[k]-old[k] for k in keys}
    return dict(delta, totalMinutes=sum(delta.values()))


def audit(data, candidate, now):
    require(isinstance(candidate, str) and re.fullmatch("[0-9a-f]{40}", candidate))
    require(data["schema"]=="factory.candidate.v1" and data["commit"]==candidate)
    targets = data["platforms"]
    required = data["required"]
    require(type(required) is list and required and all(label(p) for p in required))
    require(len(set(required))==len(required) and type(targets) is dict and not targets.keys()-set(required))
    outcome = data["decision"]
    require(outcome in ("release","rework","stop"))
    global_gaps = []
    owner, reviewer = data.get("owner"), data.get("reviewer")
    if not label(owner) or not label(reviewer) or owner.strip().casefold()==reviewer.strip().casefold():
        global_gaps.append("independent-review")
    for field in ("installationGuide", "operationsGuide", "reviewReference", "rationale"):
        if not label(data.get(field)):
            global_gaps.append(field)
    cost = compare_cost(data.get("phase500"), data.get("current"))
    if cost is None:
        global_gaps.append("cost-comparison")
    rows = []
    for name in required:
        item = targets.get(name)
        if not item:
            rows.append(dict(platform=name, blockers=["platform-missing"]))
            continue
        require(type(item) is dict)
        errors = []
        if item.get("commit") != candidate:
            errors.append("commit")
        if item.get("mode") != "real" or item.get("passed") is not True:
            errors.append("test")
        if not label(item.get("reference")):
            errors.append("reference")
        if not label(item.get("limits")):
            errors.append("limits")
        if not label(item.get("rollback")) or item.get("rollbackTested") is not True:
            errors.append("rollback")
        try:
            if not instant(item["checkedAt"]) <= now < instant(item["validUntil"]):
                errors.append("expired-or-future")
        except (ValueError,TypeError,KeyError,OverflowError):
            errors.append("time")
        risks = item.get("risks")
        if type(risks) is not list:
            errors.append("risk-inventory")
        else:
            for index, risk in enumerate(risks, 1):
                require(type(risk) is dict)
                if not label(risk.get("reference")) or not label(risk.get("owner")):
                    errors.append(f"risk-{index}-owner-or-reference")
                if risk.get("state")!="resolved":
                    errors.append(f"risk-{index}-unresolved")
        rows.append(dict(platform=name, blockers=errors))
    complete = not global_gaps and all(not row["blockers"] for row in rows)
    return dict(schema="factory.release-review.v1",commit=candidate,decision=outcome,
                checkedAt=now.isoformat(), globalBlockers=global_gaps, platforms=rows,
                differenceFrom500=cost, evidenceComplete=complete,
                inconsistent=outcome=="release" and not complete, release=None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input",type=Path)
    parser.add_argument("--commit",required=True)
    args = parser.parse_args()
    try:
        require(args.input.stat().st_size <= 1024*1024)
        data = json.loads(args.input.read_text(encoding="utf-8-sig"), object_pairs_hook=unique_fields)
        result = audit(data, args.commit, datetime.now(timezone.utc))
    except (AttributeError, KeyError, TypeError, ValueError, OSError, OverflowError, RecursionError):
        parser.error("Review format, candidate SHA and mandatory fields")
    print(json.dumps(result, indent=2))
    return int(not result["evidenceComplete"] or result["decision"]!="release")


if __name__=="__main__":
    raise SystemExit(main())
