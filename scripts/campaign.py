"""Plan dependent GitHub changes and prepare isolated local worktrees."""
import argparse
from graphlib import TopologicalSorter
import json
from pathlib import Path
import re
import subprocess
import sys

import yaml
from scripts.projects import git, identify, project
from scripts.release import require_evidence


def plan(manifest):
    data = yaml.safe_load(manifest.read_text())
    if not isinstance(data, dict) or set(data) != {"id", "contract", "changes"}:
        raise ValueError("ID, contract and changes required")
    name, changes = data["id"], data["changes"]
    if not isinstance(name, str) or not re.fullmatch("[a-z][a-z0-9-]{0,47}", name):
        raise ValueError("Invalid campaign ID")
    if not isinstance(data["contract"], str) or not data["contract"].strip():
        raise ValueError("Empty contract")
    if not isinstance(changes, list) or len(changes) < 2:
        raise ValueError("At least two project changes required")
    items = {}
    for entry in changes:
        if not isinstance(entry, dict) or not {"project", "scope", "after"} <= entry.keys():
            raise ValueError("Project, scope and predecessor required")
        if entry.keys() - {"project", "scope", "after", "pr", "report", "base", "issue", "spec"}:
            raise ValueError("Unknown field")
        key = entry["project"]
        profile = project(key)
        if key in items or not isinstance(entry["scope"], str) or not entry["scope"].strip():
            raise ValueError("Project duplicate or missing scope")
        deps = entry["after"]
        if not isinstance(deps, list) or len(deps) != len(set(deps)):
            raise ValueError("Invalid predecessor list")
        if "pr" in entry and (type(entry["pr"]) is not int or entry["pr"] < 1):
            raise ValueError("Invalid PR number")
        if "issue" in entry and (type(entry["issue"]) is not int or entry["issue"] < 1):
            raise ValueError("Invalid issue number")
        if "spec" in entry and (not isinstance(entry["spec"], str)
                                or not re.fullmatch("[0-9a-f]{40}", entry["spec"])):
            raise ValueError("Invalid Spec-SHA")
        if "report" in entry and not isinstance(entry["report"], str):
            raise ValueError("Invalid reporting path")
        items[key] = {**entry, "repository": profile["repository"], "type": profile["type"],
                      "base": entry.get("base", "main"), "branch": f"factory/{name}-{key}",
                      "id": name, "contract": data["contract"]}
    if any(dep not in items for item in items.values() for dep in item["after"]):
        raise ValueError("Unknown predecessor")
    order = TopologicalSorter({k: v["after"] for k, v in items.items()}).static_order()
    return [items[k] for k in order]


def spec(item):
    return (f"# {item['id']} · {item['project']}\n\n## Shared requirements\n\n"
            f"{item['contract']}\n\n## Local scope\n\n{item['scope']}\n\n"
            f"## Handoff\n\nPredecessors: {', '.join(item['after']) or 'None'}\n\n"
            "- [ ] Contract and specific Spec-SHA released\n"
            "- [ ] Acceptance criteria and regression tests demonstrated\n"
            "- [ ] Report for current HEAD and independent review available\n"
            "- [ ] All predecessors merged in the intended target branch\n")


def stage(item, checkout, out):
    checkout, out = checkout.resolve(), out.resolve()
    identity = identify(item["project"], checkout)
    if git(checkout, "status", "--porcelain") or git(checkout, "branch", "--show-current") != item["base"]:
        raise ValueError("Use clean checkout in the intended base branch")
    if out.exists() or out.is_relative_to(checkout):
        raise ValueError("New work directory required outside of checkout")
    rel = Path("docs/specs") / (item["id"] + ".md")
    if (checkout / rel).exists() or any((checkout / p).is_symlink() for p in (rel, *rel.parents)):
        raise ValueError("Specification already exists or path is linked")
    git(checkout, "worktree", "add", "-b", item["branch"], str(out), identity["head"])
    target = out / rel
    if not target.resolve().is_relative_to(out):
        raise ValueError("Uncertain destination path")
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("x", encoding="utf-8") as file:
        file.write(spec(item))
    return {"branch": item["branch"], "spec": str(target), "base_sha": identity["head"]}


def lookup(item):
    fields = "number,state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid,reviews,reviewDecision,url,author,body,commits,mergedAt,files"
    return json.loads(subprocess.check_output(
        ["gh", "pr", "view", str(item["pr"]), "--repo", item["repository"], "--json", fields],
        text=True, timeout=30, stderr=subprocess.DEVNULL))


def readiness(item, pr, report):
    if (pr.get("number") != item["pr"] or pr.get("isCrossRepository") is not False
            or pr.get("baseRefName") != item["base"] or pr.get("headRefName") != item["branch"]):
        return "wrong-target"
    head = pr["headRefOid"]
    if pr["state"] == "MERGED":
        return "merged"
    if pr["state"] != "OPEN" or pr["isDraft"]:
        return "closed-or-draft"
    if pr.get("reviewDecision") in ("CHANGES_REQUESTED", "REVIEW_REQUIRED"):
        return "review-required"
    latest = {}
    for review in pr["reviews"]:
        if review["state"] in ("APPROVED", "CHANGES_REQUESTED", "DISMISSED"):
            latest[review["author"]["login"]] = review
    if (any(r["state"] == "CHANGES_REQUESTED" for r in latest.values())
            or not any(r["state"] == "APPROVED" and (r.get("commit") or {}).get("oid") == head
                       for r in latest.values())):
        return "review-required"
    try:
        require_evidence(report, item["project"], {**item, "head": head})
    except (ValueError, KeyError, TypeError, AttributeError):
        return "report-required"
    return "ready-for-human"


def status(items, folder, reader=lookup):
    results = {}
    for item in items:
        key = item["project"]
        pending = [dep for dep in item["after"] if results[dep]["status"] != "merged"]
        entry = {"waiting_for": pending, "status": "no-pr"}
        if "pr" in item:
            pr = reader(item)
            report = {}
            if item.get("report"):
                path = (folder / item["report"]).resolve()
                if not path.is_relative_to(folder.resolve()):
                    raise ValueError("Reports must be in the manifest folder")
                if path.is_file():
                    report = json.loads(path.read_text())
            state = readiness(item, pr, report)
            if pending and state != "wrong-target":
                state = "order-violation" if state == "merged" else "waiting"
            entry.update(status=state, head=pr["headRefOid"], url=pr["url"])
        results[key] = entry
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["plan", "stage", "status"])
    parser.add_argument("manifest", type=Path)
    parser.add_argument("--project")
    parser.add_argument("--checkout", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    try:
        items = plan(args.manifest)
        if args.action == "stage":
            targets = [i for i in items if i["project"] == args.project]
            if not targets or not args.checkout or not args.out:
                raise ValueError("stage requires --project, --checkout and --out")
            result = stage(targets[0], args.checkout, args.out)
        elif args.action == "status":
            result = status(items, args.manifest.parent)
        else:
            result = items
        print(json.dumps(result, ensure_ascii=False, indent=2))
    except (KeyError, TypeError, ValueError, OSError, yaml.YAMLError, subprocess.SubprocessError) as error:
        print(f"Coordination blocked: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
