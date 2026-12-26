"""Read-only portfolio metrics. Only scoped summaries cross the dashboard bridge."""
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path
import re
import sqlite3

DEBT = {"tech-debt", "technical-debt", "technische-schulden", "technikschulden"}
OUTCOMES = {"passed", "repaired", "failed"}


def events(report):
    stamp = report["recordedAt"].replace(" ", "T", 1).replace(" UTC", "+00:00")
    base = dict(started=stamp, commit=report["head"], source="report")
    # Optional suites precede the full test step. Keep the last executed step per mode.
    seen = set()
    for step in reversed(report.get("steps", [])):
        if (step["name"] not in ("flutter test", "flutter analyze")
                or step["name"] in seen or step["status"] == "skipped"):
            continue
        seen.add(step["name"])
        status = step["status"]
        # The CLI may reject a passing test only because of the coverage gate.
        if (step["name"] == "flutter test" and status == "failed"
                and report.get("diagnosis") == "coverage" and step.get("exitCode") == 0):
            status = "passed"
        yield dict(base, mode=step["name"].split()[-1], status=status)
    if "coverage" in report:
        yield dict(base, mode="coverageReport", coverage=report["coverage"], status="passed")


def summarize(records, now):
    checks = {}
    days = {}
    packages = None
    coverage = None
    findings = None
    cutoff = now - timedelta(days=30)
    for row in sorted(records, key=lambda r: datetime.fromisoformat(r["started"]), reverse=True):
        when = datetime.fromisoformat(row["started"]).astimezone(timezone.utc)
        if when > now:
            continue
        mode, status = row["mode"], row["status"]
        meta = dict(commit=row.get("commit", "")[:12], started=row["started"],
                    dirty=bool(row.get("changes")), source=row.get("source", "local"))
        if mode == "outdated":
            if packages is None and status == "passed":
                direct = [p for p in row.get("packages", []) if p["direct"]]
                packages = dict(meta, count=len(direct), names=[p["name"] for p in direct[:8]])
            continue
        if coverage is None and row.get("coverage"):
            cov = row["coverage"]
            coverage = dict(meta, covered=cov["covered"], total=cov["total"], minimum=cov["minimum"])
        if mode == "coverage":
            mode = "test"
        if mode not in ("test", "analyze") or status == "cancelled":
            continue
        if mode not in checks:
            checks[mode] = dict(meta, status=status)
            if mode == "analyze" and row.get("findings") is not None:
                findings = dict(row["findings"], truncated=bool(row.get("truncated")))
        if (now.date() - when.date()).days < 30:
            day = days.setdefault(when.date().isoformat(), {"passed": 0, "failed": 0, "other": 0})
            day["passed" if status in ("passed", "repaired") else
                "failed" if status == "failed" else "other"] += 1

    score = None
    reasons = []
    metrics = list(checks.values()) + ([coverage] if coverage else [])
    for mode, title in (("test", "Tests"), ("analyze", "Analysis")):
        if mode not in checks or checks[mode]["status"] not in OUTCOMES:
            reasons.append(title + " open")
    if not coverage:
        reasons.append("Coverage missing")
    if any(m["dirty"] for m in metrics):
        reasons.append("Local changes")
    if any(not re.fullmatch("[a-f0-9]{12}", m["commit"]) for m in metrics):
        reasons.append("Commit unknown")
    if len({m["commit"] for m in metrics}) > 1:
        reasons.append("Different Commits")
    if any(datetime.fromisoformat(m["started"]) < cutoff for m in metrics):
        reasons.append("Older than 30 Days")
    if not reasons:
        score = round(40 * (checks["test"]["status"] != "failed") +
                      30 * (checks["analyze"]["status"] != "failed") +
                      30 * coverage["covered"] / coverage["total"], 1)
    return dict(checks=checks, coverage=coverage, days=days, score=score,
                reasons=reasons, packages=packages, findings=findings)


def portfolio(host, projects, links, admin):
    now = datetime.now(timezone.utc)
    records = defaultdict(list)
    tasks = defaultdict(list)
    failed = False
    if admin:
        try:
            for row in host.monitor.summaries(projects if host.desktop else links):
                records[row["key"]].append(row)
        except (sqlite3.Error, OSError, ValueError, KeyError, TypeError):
            failed = True
    for report in host.store.recent_runs():
        if report["project"] in projects:
            records[report["project"]].extend(events(report))
    for task in host.store.board.list():
        key = task["project"]
        if key not in projects or task["archived"] or task["state"] == "done":
            continue
        if any("-".join(v.casefold().split()) in DEBT for v in [task["category"], *task["labels"]]):
            tasks[key].append(dict(id=task["id"], title=task["title"], priority=task["priority"]))
    rows = []
    for key, project in projects.items():
        metrics = summarize(records[key], now)
        directory = None
        if host.tools and key in links:
            directory = str((Path(links[key]) / project.get("directory", ".")).resolve())
        rows.append(dict(key=key, repository=project["repository"], directory=directory,
                         debt=tasks[key], **metrics))
    return dict(rows=rows, historyError=failed, today=now.date().isoformat())
