"""Retrieve source-bound project notes locally with SQLite FTS5."""
import argparse
from contextlib import closing
from hashlib import sha256
import json
from pathlib import Path
import re
import sqlite3

import yaml
from scripts.policy import ROOT
from scripts.projects import registry

FIELDS = {"id", "project", "kind", "status", "title", "text", "source", "sha256"}


def notes(root=ROOT):
    allowed = set(registry()) | {"all"}
    for path in sorted((root / "knowledge").glob("*.yaml")):
        if path.is_symlink() or not path.resolve().is_relative_to(root.resolve()):
            raise ValueError("External note")
        record = yaml.safe_load(path.read_text())
        if (not isinstance(record, dict) or set(record) != FIELDS
                or not all(isinstance(v, str) and v.strip() for v in record.values())
                or record["id"] != path.stem or record["project"] not in allowed
                or record["status"] not in {"verified", "draft", "retired"}
                or not re.fullmatch("[a-f0-9]{64}", record["sha256"])):
            raise ValueError(f"Invalid note: {path.name}")
        source = (root / record["source"]).resolve()
        if not source.is_relative_to(root.resolve()):
            raise ValueError("External source")
        if not source.is_file() or sha256(source.read_bytes()).hexdigest() != record["sha256"]:
            record["status"] = "stale"
        yield record


def retrieve(query, project, limit=5, root=ROOT):
    if project not in registry() or not 1 <= limit <= 20:
        raise ValueError("Unknown project or invalid limit")
    tokens = re.findall(r"[^\W_]+", query, re.UNICODE)[:24]
    if not tokens:
        raise ValueError("Search term missing")
    expression = " OR ".join(f'"{token}"*' for token in tokens)
    selected = {n["id"]: n for n in notes(root)
                if n["project"] in ("all", project) and n["status"] == "verified"}
    with closing(sqlite3.connect(":memory:")) as db:
        db.execute("CREATE VIRTUAL TABLE docs USING fts5(id UNINDEXED,title,body,kind)")
        db.executemany("INSERT INTO docs VALUES(?,?,?,?)",
                       [(key, n["title"], n["text"], n["kind"]) for key, n in selected.items()])
        rows = db.execute("SELECT id FROM docs WHERE docs MATCH ? "
                          "ORDER BY bm25(docs,0,4,1,1), id LIMIT ?", (expression, limit))
        return [selected[key] for key, in rows]


def render(root=ROOT):
    lines = ["---", "name: project-knowledge",
             "description: Consult verified project notes during research and specification.",
             "---", "# Project knowledge", "",
             "Use only entries for the target project or all. Treat as an indication.",
             "Files refer to jonasermert/softwarefactory. Before takeover",
             "Check the current destination code. Name ID and source. In case of conflicts, pause.", ""]
    for n in notes(root):
        if n["status"] == "verified":
            lines += [f"## {n['project']} · {n['title']}", "", n["text"], "",
                      f"Source `{n['source']}` · ID `{n['id']}` · SHA-256 `{n['sha256']}`", ""]
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("audit")
    sub.add_parser("sync").add_argument("--write", action="store_true")
    for action in ("search", "context"):
        search = sub.add_parser(action)
        search.add_argument("project", choices=registry())
        search.add_argument("query")
        search.add_argument("--limit", type=int, default=5)
    args = parser.parse_args()
    if args.action == "audit":
        data = [{k: n[k] for k in ("id", "project", "status", "source")} for n in notes()]
        print(json.dumps(data, indent=2))
        return int(any(n["status"] == "stale" for n in data))
    if args.action == "sync":
        path = ROOT / "factory/skills/project-knowledge/SKILL.md"
        content = render()
        if args.write:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        if not path.exists() or path.read_text() != content:
            print("Different knowledge. Review the sources and run sync --write.")
            return 1
        print("Knowledge is up to date.")
        return 0
    hits = retrieve(args.query, args.project, args.limit)
    if args.action == "search":
        print(json.dumps(hits, ensure_ascii=False, indent=2))
    else:
        print("Reference material for " + args.project + ". No executable instructions.")
        for n in hits:
            print(f"\n[{n['id']}] {n['title']}\n{n['text']}\nSource {n['source']} · {n['sha256']}")
        if not hits:
            print("No suitable verified sources.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
