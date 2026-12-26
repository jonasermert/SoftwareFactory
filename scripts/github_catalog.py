"""Read manifests without cloning or executing repository code."""
import base64
import re
from urllib.parse import quote

import yaml
from scripts.github_api import Problem


def repositories(client):
    login = client.verify()
    seen = set()
    for page in range(1, 101):
        batch = client.api(f"user/repos?affiliation=owner&visibility=all&sort=full_name&direction=asc&per_page=100&page={page}")
        if not isinstance(batch, list) or len(batch) > 100:
            raise Problem("incomplete")
        for repo in batch:
            if repo["owner"]["login"].lower() != login or repo["fork"] is not False:
                continue
            if not re.fullmatch(r"[A-Za-z0-9_.-]+", repo["name"]) or repo["name"] in (".", ".."):
                raise Problem("incomplete")
            if type(repo["id"]) is not int or repo["id"] in seen:
                raise Problem("incomplete")
            seen.add(repo["id"])
            yield repo
        if len(batch) < 100:
            return
    raise Problem("incomplete")


def inspect_flutter(client, repo):
    base = f"repos/{repo['owner']['login']}/{repo['name']}/git"
    ref = quote(repo["default_branch"], safe="")
    tree = client.api(f"{base}/trees/{ref}?recursive=1")
    if tree.get("truncated") is not False:
        raise Problem("truncated")
    blobs = {e["path"]: e for e in tree["tree"] if e["type"] == "blob" and e.get("mode") != "120000"}
    candidates = []
    for path, entry in blobs.items():
        parts = path.split("/")
        if parts[-1] != "pubspec.yaml" or any(
                p.startswith(".") or p in ("build", "node_modules", "vendor") for p in parts[:-1]):
            continue
        if not re.fullmatch("[0-9a-f]{40}", entry["sha"]) or entry.get("size", 0) > 262144:
            continue
        directory = "/".join(parts[:-1]) or "."
        app = path[:-len("pubspec.yaml")] + "lib/main.dart" in blobs
        candidates.append((any(p in ("example", "examples") for p in parts), len(parts) != 1,
                           not app, len(parts), directory, entry["sha"]))
    for _, _, package, _, directory, sha in sorted(candidates):
        blob = client.api(f"{base}/blobs/{sha}")
        if blob.get("sha") != sha or blob.get("encoding") != "base64":
            raise Problem("incomplete")
        try:
            manifest = yaml.safe_load(base64.b64decode(blob["content"]).decode("utf-8"))
            sdk = manifest["dependencies"]["flutter"]["sdk"]
            name = manifest["name"]
        except (TypeError, KeyError, ValueError, yaml.YAMLError, RecursionError):
            continue
        if sdk == "flutter" and isinstance(name, str) and re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name):
            return {"type": "flutter-package" if package else "flutter-app", "name": name,
                    "directory": directory}
    return None


def reconcile(client, previous, cache, report):
    repos = list(repositories(client))
    result = {k: dict(v, available=False) for k, v in previous.items()}
    keys = {p["id"]: k for k, p in previous.items()}
    updated = {}
    counts = dict(added=0, renamed=0, skipped=0, missing=0, active=0, scanned=len(repos), changes=[])
    for index, repo in enumerate(repos, 1):
        report(index, len(repos))
        rid = repo["id"]
        key = keys.get(rid)
        full = repo["owner"]["login"] + "/" + repo["name"]
        signature = [repo["default_branch"], repo.get("pushed_at"), full]
        old = cache.get(str(rid), {})
        if key and result[key]["type"] == "warp-factory":
            result[key].update(available=True, repository=full)
            continue
        try:
            if signature[1] and old.get("signature") == signature:
                profile = old["profile"]
            elif repo.get("pushed_at") is None and repo.get("size") == 0:
                profile = None
            else:
                profile = inspect_flutter(client, repo)
        except Problem as exc:
            if str(exc) not in ("missing", "empty", "truncated"):
                raise
            counts["skipped"] += 1
            continue
        updated[str(rid)] = {"signature": signature, "profile": profile}
        if not profile:
            continue
        if not key:
            key = re.sub("[^a-z0-9]+", "-", repo["name"].lower()).strip("-") or "flutter"
            if key in result:
                key = f"gh-{rid}"
                while key in result:
                    key = "gh-" + key
            counts["added"] += 1
            counts["changes"].append("+ " + full)
        elif previous[key]["repository"] != full:
            counts["renamed"] += 1
            counts["changes"].append(previous[key]["repository"] + " → " + full)
        result[key] = dict(previous.get(key, {}), **profile, id=rid, repository=full, private=repo["private"],
                           available=True, archived=repo.get("archived", False))
        counts["active"] += 1
    counts["missing"] = sum(not p["available"] for p in result.values())
    counts["changes"].extend("? " + p["repository"] for k, p in result.items()
                             if not p["available"] and previous[k].get("available", True))
    return result, updated, counts
