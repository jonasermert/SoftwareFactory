"""Aggregate sanitized local reports by UTC calendar period."""
import argparse
from collections import defaultdict
import csv
from datetime import datetime, timedelta, timezone
from io import StringIO
import json
from pathlib import Path

from scripts.history import entries, STATES
from scripts.policy import ROOT
from scripts.projects import registry

PERIODS = ("day", "week", "month")
WORKERS = {p.parent.name for p in ROOT.glob("factory/workers/*/worker.md")}


def periods(today, unit):
    if unit == "month":
        index = today.year * 12 + today.month - 1
        return [today.replace(year=i // 12, month=i % 12 + 1, day=1)
                for i in range(index - 11, index + 1)]
    weekly = unit == "week"
    end = today - timedelta(days=today.weekday() if weekly else 0)
    return [end - timedelta(days=i * (7 if weekly else 1))
            for i in reversed(range(12 if weekly else 14))]


def measurements(path, row):
    # Separate evidence keeps original run reports immutable.
    folder = path.parent / "usage"
    source = folder / path.name
    try:
        if folder.is_symlink() or source.is_symlink() or source.stat().st_size > 8192 or not source.is_file():
            return {}
        data = json.loads(source.read_text(encoding="utf-8"))
        if (not isinstance(data, dict) or data.get("project") != row["project"]
                or not row["head"] or data.get("head") != row["head"]):
            return {}
    except (OSError, ValueError, RecursionError):
        return {}
    result = {}
    worker = data.get("worker")
    if isinstance(worker, str) and worker in WORKERS:
        result["worker"] = worker
    if data.get("source") not in ("meter", "invoice", "provider"):
        return result
    amount, currency = data.get("costMicros"), data.get("currency")
    if type(amount) is int and 0 <= amount <= 10**12 and currency in ("EUR", "USD"):
        result[currency] = amount
    busy, capacity = data.get("busySeconds"), data.get("capacitySeconds")
    if ("worker" in result and type(busy) is int and type(capacity) is int
            and 0 <= busy <= capacity <= 86400 and capacity > 0):
        result.update(busy=busy, capacity=capacity)
    return result


class Summary:
    def __init__(self):
        self.values = dict(runs=0, **dict.fromkeys(sorted(STATES), 0), timed=0,
                           costed=0, EUR=None, USD=None, measured=0)
        self.seconds = self.busy = self.capacity = 0

    def add(self, row, usage):
        v = self.values
        v["runs"] += 1
        v[row["status"]] += 1
        if "seconds" in row:
            v["timed"] += 1
            self.seconds += row["seconds"]
        for code in ("EUR", "USD"):
            if code in usage:
                v[code] = (v[code] or 0) + usage[code]
                v["costed"] += 1
        if "capacity" in usage:
            v["measured"] += 1
            self.busy += usage["busy"]
            self.capacity += usage["capacity"]

    def result(self):
        v = self.values
        return dict(**v, averageSeconds=round(self.seconds / v["timed"], 3) if v["timed"] else None,
                    utilization=round(100 * self.busy / self.capacity, 2) if self.capacity else None)


def analyze(folder, unit="day", project=None, now=None, allowed=None, catalog=None):
    if unit not in PERIODS or (project is not None and
                              (not isinstance(project, str) or project not in (registry() if catalog is None else catalog))):
        raise ValueError("Invalid analytics filter")
    now = now or datetime.now(timezone.utc)
    dates = periods(now.date(), unit)
    timeline = {day: Summary() for day in dates}
    projects, workers = defaultdict(Summary), defaultdict(Summary)
    total = Summary()
    for stamp, path, row in entries(folder):
        if allowed is not None and row["project"] not in allowed:
            continue
        if project is not None and row["project"] != project:
            continue
        if stamp > now or stamp.date() < dates[0]:
            continue
        day = next(day for day in reversed(dates) if day <= stamp.date())
        info = measurements(path, row)
        for group in (total, timeline[day], projects[row["project"]], workers[info.get("worker", "")]):
            group.add(row, info)
    return dict(unit=unit, project=project, asOf=now.isoformat(timespec="seconds"),
                total=total.result(),
                timeline={d.isoformat(): v.result() for d, v in timeline.items()},
                projects={k: projects[k].result() for k in sorted(projects)},
                workers={k: workers[k].result() for k in sorted(workers)})


def export_csv(report):
    output = StringIO()
    writer = csv.writer(output)
    fields = list(report["total"])
    writer.writerow(["unit", "project", "asOf", "group", "key",
                     *[f + "Micros" if f in ("EUR", "USD") else f for f in fields]])
    for group in ("total", "timeline", "projects", "workers"):
        rows = {"all": report["total"]} if group == "total" else report[group]
        for key, row in rows.items():
            writer.writerow([report["unit"], report["project"], report["asOf"], group, key,
                             *[row[f] for f in fields]])
    return output.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--unit", choices=PERIODS, default="day")
    parser.add_argument("--project", choices=registry())
    parser.add_argument("--format", choices=("json", "csv"), default="json")
    args = parser.parse_args()
    report = analyze(args.folder, args.unit, args.project)
    if args.format == "csv":
        print(export_csv(report), end="")
    else:
        print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
