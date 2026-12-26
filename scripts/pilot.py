"""Local pilot evidence. Only the CLI reads GitHub. Human decisions never merge PRs."""
import argparse
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import time

import yaml
from scripts.access import Access, Denied, audit
from scripts.campaign import lookup, plan, readiness
from scripts.policy import ROOT
from scripts.projects import registry

TTL = 3600


def fingerprint(data):
    return hashlib.sha256(json.dumps(data, sort_keys=True).encode()).hexdigest()


def tables(db):
    db.execute("CREATE TABLE IF NOT EXISTS pilot_state(id INTEGER PRIMARY KEY, payload TEXT)")
    db.execute("""CREATE TABLE IF NOT EXISTS pilot_decisions(
        id INTEGER PRIMARY KEY, binding TEXT, verdict TEXT, actor TEXT, reason TEXT, stamp INTEGER)""")


def fetch(item):
    pr = lookup(item)
    # Bind approval to the issue and the exact spec file at both commits.
    repo = item["repository"]
    def api(route):
        return json.loads(subprocess.check_output(
            ["gh", "api", "--hostname", "github.com", f"repos/{repo}/{route}"],
            timeout=15, stderr=subprocess.DEVNULL))
    issue = api(f"issues/{item['issue']}")
    if "pull_request" in issue or issue.get("html_url") != f"https://github.com/{repo}/issues/{item['issue']}":
        raise ValueError("Issue missing")
    def blob(sha):
        data = api(f"contents/docs/specs/{item['id']}.md?ref={sha}")
        if data.get("type") != "file" or not data.get("sha"):
            raise ValueError("Spec missing")
        return data["sha"]
    expected = blob(item["spec"])
    if pr["headRefOid"] != item["spec"] and expected != blob(pr["headRefOid"]):
        pr["files"] = []
    return pr


def observe(item, folder, reader=fetch):
    key, repo = item["project"], item["repository"]
    row = {k: item[k] for k in ("project", "repository", "base", "branch", "scope", "after")}
    row.update(issue=item.get("issue"), pr=item.get("pr"), spec=item.get("spec"), status="no-pr")
    if not item.get("pr"):
        return row
    try:
        pr = reader(item)
        head = pr["headRefOid"]
        if (not re.fullmatch("[0-9a-f]{40}", head) or pr["number"] != item["pr"]
                or pr["url"] != f"https://github.com/{repo}/pull/{item['pr']}"
                or pr["isCrossRepository"] is not False or pr["baseRefName"] != item["base"]
                or pr["headRefName"] != item["branch"]):
            return dict(row, status="wrong-target")
        row.update(head=head, draft=pr["isDraft"], state=pr["state"])
        if pr["state"] not in ("OPEN", "MERGED"):
            return dict(row, status="closed")
        if not row["issue"] or not re.search(rf"(?im)^Refs #{row['issue']}\s*$", pr["body"]):
            return dict(row, status="issue-required")
        spec = row["spec"]
        if (not spec or spec not in [c["oid"] for c in pr["commits"]]
                or f"docs/specs/{item['id']}.md" not in [f["path"] for f in pr["files"]]):
            return dict(row, status="spec-required")
        if head == spec:
            return dict(row, status="spec-only" if pr["state"] == "OPEN" else "premature-merge")
        if pr["isDraft"]:
            return dict(row, status="draft")
        report = {}
        if item.get("report"):
            path = (folder / item["report"]).resolve()
            if not path.is_relative_to(folder.resolve()):
                return dict(row, status="invalid-report")
            if path.is_file() and path.stat().st_size <= 2_000_000:
                report = json.loads(path.read_text())
        # Re-evaluate the exact reviewed head even after GitHub marks it merged.
        author = pr["author"]["login"].casefold()
        reviews = [r for r in pr["reviews"] if r["author"]["login"].casefold() != author
                   and not r["author"]["login"].lower().endswith("[bot]")]
        check = readiness(item, dict(pr, state="OPEN", reviews=reviews), report)
        row["status"] = check
        if check == "ready-for-human":
            row.update(reportHash=fingerprint(report), steps=len(report["steps"]))
            if item["type"].startswith("flutter-"):
                cov = report["coverage"]
                row["coverage"] = round(cov["covered"] * 100 / cov["total"], 2)
            if pr["state"] == "MERGED":
                merged = datetime.fromisoformat(pr["mergedAt"])
                if merged.tzinfo is None:
                    raise ValueError()
                row["merged"] = merged.timestamp()
        return row
    except (OSError, KeyError, TypeError, AttributeError, ValueError, subprocess.SubprocessError):
        return dict(row, status="unavailable")


def refresh(access, manifest, reader=fetch):
    items = plan(manifest)
    checked = int(time.time())
    rows = [observe(item, manifest.parent, reader) for item in items]
    data = dict(id=items[0]["id"], contract=items[0]["contract"], projects=rows,
                checked=checked, binding=fingerprint(items))
    with access.transaction() as db:
        tables(db)
        db.execute("INSERT OR REPLACE INTO pilot_state VALUES(1,?)", (json.dumps(data),))
        return view(db, data)


def latest(db, binding):
    result = db.execute("""SELECT actor,verdict,reason,stamp FROM pilot_decisions
        WHERE binding=? ORDER BY id DESC LIMIT 1""", (binding,)).fetchone()
    return dict(result) if result else None


def view(db, data):
    expired = not 0 <= time.time() - data["checked"] < TTL
    done, rows = {}, []
    for original in data["projects"]:
        row = dict(original)
        pending = [dep for dep in row["after"] if dep not in done]
        spec_key = fingerprint([data["binding"], row["project"], row.get("spec"),
                                {k: done.get(k) for k in row["after"]}])
        spec = latest(db, spec_key)
        approval_key = fingerprint([spec_key, row.get("head"), row.get("reportHash"), spec])
        final = latest(db, approval_key)
        merged = row.get("merged")
        status = row["status"]
        action = None
        if expired:
            status = "expired"
        elif pending:
            status = "order-violation" if row.get("state") == "MERGED" else "waiting"
        elif status == "spec-only":
            if spec and spec["verdict"] == "approve":
                status = "implementation"
            else:
                action = "spec"
        elif status in ("draft", "review-required", "report-required", "ready-for-human"):
            if not spec or spec["verdict"] != "approve":
                status = "spec-unapproved"
            elif status == "ready-for-human":
                if merged and any(done[dep] >= merged for dep in row["after"]):
                    status = "order-violation"
                elif final and final["verdict"] == "approve":
                    if not merged:
                        status = "awaiting-merge"
                    elif final["stamp"] > merged:
                        status = "premature-merge"
                    else:
                        status = "accepted"
                        done[row["project"]] = merged
                elif merged:
                    status = "premature-merge"
                else:
                    action = "accept"
        decision = spec if action == "spec" else final
        if action and decision:
            status = decision["verdict"]
        row.update(status=status, waiting=pending, action=action, specDecision=spec, decision=final)
        if action:
            row["key"] = spec_key if action == "spec" else approval_key
        rows.append(row)
    result = dict(id=data["id"], contract=data["contract"], checked=data["checked"],
                  projects=rows, complete=len(done) == len(rows))
    result["revision"] = fingerprint(result)
    if result["complete"]:
        result["evidence"] = fingerprint([data["binding"], rows])
    return result


def panel(db, user, request, projects):
    tables(db)
    saved = db.execute("SELECT payload FROM pilot_state WHERE id=1").fetchone()
    if not saved:
        return {"projects": [], "complete": False}
    data = json.loads(saved[0])
    keys = {p["project"] for p in data["projects"]}
    if not keys <= set(projects) or (user["role"] != "admin" and not keys <= set(user["projects"])):
        raise Denied()
    result = view(db, data)
    if request == {"action": "list"}:
        return result
    if user["role"] not in ("admin", "operator"):
        raise Denied()
    if request.get("revision") != result["revision"]:
        raise Denied(409, "stale")
    row = next((p for p in result["projects"] if p["project"] == request.get("project")), None)
    if not row or not row["action"] or request.get("action") != row["action"]:
        raise Denied()
    reason, verdict = request.get("reason"), request.get("verdict")
    if verdict not in ("approve", "revise", "stop") or not isinstance(reason, str) or not 1 <= len(reason.strip()) <= 500:
        raise ValueError("Reasons missing")
    db.execute("INSERT INTO pilot_decisions(binding,verdict,actor,reason,stamp) VALUES(?,?,?,?,?)",
               (row["key"], verdict, user["name"], reason.strip(), int(time.time())))
    audit(db, user["name"], "pilot." + row["action"] + "." + verdict, row["project"] + "@" + row["head"])
    return view(db, data)


def release_proof():
    expected = fingerprint(plan(ROOT / "campaigns/regression-pilot.yaml"))
    with local().transaction() as db:
        tables(db)
        row = db.execute("SELECT payload FROM pilot_state WHERE id=1").fetchone()
        if row:
            data = json.loads(row[0])
            if data["binding"] == expected:
                return view(db, data).get("evidence")
    return None


def local():
    folder = Path(os.environ.get("FACTORY_STATE", ROOT / ".factory"))
    folder.mkdir(exist_ok=True, parents=True)
    return Access(folder / "board.sqlite3", registry())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["refresh", "evidence"])
    parser.add_argument("manifest", type=Path)
    args = parser.parse_args()
    try:
        result = refresh(local(), args.manifest)
        print(json.dumps(result, indent=2, ensure_ascii=False))
        return 2 if args.action == "evidence" and not result["complete"] else 0
    except (ValueError, KeyError, TypeError, sqlite3.Error, OSError, yaml.YAMLError) as exc:
        print(f"Pilot test blocked: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
