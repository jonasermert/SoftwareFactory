"""Read a bounded repository summary via the operator's GitHub CLI."""
import argparse
from datetime import datetime, timezone
import json
import os
import re
import subprocess
from threading import Lock
from pathlib import Path
from scripts.github_api import Client, Problem
from time import monotonic

from scripts.projects import registry
from scripts.policy import ROOT
from scripts.issue_links import REPO

QUERY = """
query FactorySummary($owner:String!, $name:String!) {
  repository(owner:$owner, name:$name) {
    nameWithOwner databaseId
    pullRequests(first:20,orderBy:{field:UPDATED_AT,direction:DESC}) {
      nodes { number title state isDraft reviewDecision headRefOid updatedAt }
    }
    issues(first:20,orderBy:{field:UPDATED_AT,direction:DESC}) {
      nodes { number title state updatedAt }
    }
    defaultBranchRef {
      name target { ... on Commit {
        history(first:20) { nodes { oid messageHeadline committedDate } }
      } }
    }
  }
}
"""


def sha(value):
    if not isinstance(value, str) or not re.fullmatch("[0-9a-f]{40}", value):
        raise ValueError("Invalid SHA")
    return value


def string(value):
    if not isinstance(value, str):
        raise ValueError("Invalid text")
    return value[:500]


def entries(connection):
    nodes = connection["nodes"]
    if not isinstance(nodes, list) or len(nodes) > 20:
        raise ValueError("Invalid page")
    return nodes


def ticket(node, pull):
    number = node["number"]
    if type(number) is not int or number < 1:
        raise ValueError("Invalid number")
    row = dict(number=number, title=string(node["title"]), state=string(node["state"]),
               date=string(node["updatedAt"]))
    if pull:
        row.update(sha=sha(node["headRefOid"]), draft=node["isDraft"] is True,
                   review=string(node["reviewDecision"] or "UNKNOWN"))
    return row


def github_client():
    path = os.getenv("FACTORY_GITHUB_TOKEN_FILE")
    if not path:
        return Client()
    token = Path(path).read_text(encoding="utf-8").strip()
    if not token or not token.isascii() or not token.isprintable():
        raise Problem("login")
    return Client(token)


def read_repository(repository):
    owner, name = repository.split("/")
    if os.getenv("FACTORY_GITHUB_TOKEN_FILE"):
        data = github_client().api("graphql", {"query": QUERY, "variables": {"owner": owner, "name": name}})
        return parse_repository(repository, data)
    raw = subprocess.check_output(
        ["gh", "api", "--hostname", "github.com", "graphql",
         "-f", "query=" + QUERY, "-f", "owner=" + owner, "-f", "name=" + name],
        stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=8,
        env={**os.environ, "GH_PROMPT_DISABLED": "1", "GH_DEBUG": ""})
    return parse_repository(repository, json.loads(raw))


def parse_repository(repository, result):
    if not isinstance(result, dict) or result.get("errors"):
        raise ValueError("Incomplete response")
    repo = result["data"]["repository"]
    canonical = repo["nameWithOwner"]
    if canonical.lower() != repository.lower():
        ids = json.loads((ROOT / "config/github_ids.json").read_text(encoding="utf-8"))
        known = any(p["repository"] == repository and k in ids and ids[k] == repo.get("databaseId")
                    for k, p in registry().items())
        if not known or not REPO.fullmatch(canonical):
            raise ValueError("Unexpected repository")
    branch = repo["defaultBranchRef"]
    commits = [] if branch is None else entries(branch["target"]["history"])
    return {
        "repository": repository, "canonical": canonical, "repositoryId": repo.get("databaseId"), "branch": string(branch["name"]) if branch is not None else "",
        "pulls": [ticket(n, True) for n in entries(repo["pullRequests"])],
        "issues": [ticket(n, False) for n in entries(repo["issues"])],
        "commits": [dict(sha=sha(n["oid"]), title=string(n["messageHeadline"]),
                         date=string(n["committedDate"])) for n in commits],
        "fetchedAt": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    }


class GithubView:
    def __init__(self, projects, enabled):
        self.targets = {key: p["repository"] for key, p in projects.items() if key in enabled}
        self.ids = json.loads((ROOT / "config/github_ids.json").read_text(encoding="utf-8"))
        self.cache = {}
        self.locks = {key: Lock() for key in self.targets}

    def get(self, key):
        if not isinstance(key, str) or key not in self.targets:
            return {"status": "disabled"}
        with self.locks[key]:
            until, previous = self.cache.get(key, (0, {}))
            if monotonic() < until:
                return previous
            try:
                view = {**read_repository(self.targets[key]), "status": "ok"}
                if (key in self.ids and view.get("repositoryId") is not None
                        and view["repositoryId"] != self.ids[key]):
                    raise ValueError("Repository ID changed")
            except (Problem, OSError, subprocess.SubprocessError, ValueError, TypeError,
                    KeyError, AttributeError, RecursionError):
                view = {**previous, "status": "stale" if "fetchedAt" in previous else "unavailable"}
            self.cache[key] = (monotonic() + 60, view)
            return view


def main():
    projects = registry()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", choices=projects)
    key = parser.parse_args().project
    result = GithubView(projects, [key]).get(key)
    print(json.dumps(result, ensure_ascii=False))
    return 0 if result["status"] == "ok" else 1


if __name__ == "__main__":
    raise SystemExit(main())
