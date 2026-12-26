"""Synchronize explicit Warp allowlists and routing instructions from trusted profiles."""
import argparse
import json
import re
from scripts.projects import registry
from scripts.policy import ROOT, settings

FACTORY = ROOT / "factory"


def resources():
    projects = registry()
    repos = [p["repository"] for p in projects.values()]
    path = FACTORY / "factory.yaml"
    current = path.read_text()
    entries = "".join(f"  - owner: {repo.split('/')[0]}\n    name: {repo.split('/')[1]}\n"
                      for repo in repos)
    before, tail = current.split("\nrepositories:\n")
    _, after = tail.split("workerDefaults:\n")
    yield path, before + "\nrepositories:\n" + entries + "workerDefaults:\n" + after
    for name in ("factory-ready", "issue-mentioned"):
        path = FACTORY / f"automations/{name}/automation.md"
        text, count = re.subn(r"(?m)^      repos: .*", "      repos: " + json.dumps(repos),
                              path.read_text())
        if count != 1:
            raise ValueError(f"Filter missing in {name}")
        yield path, text
    limits = settings()
    lines = ["---", "name: project-routing",
             "description: Use on intake and before each write to bind the issue to one target.",
             "---", "# Declassified projects", "",
             "Only edit the repository of the original issue. For each objective",
             "the following limits and existing project architecture.", ""]
    for key, item in projects.items():
        lines.append(f"- {item['repository']} ({item['type']}, {item['name']}) — {item['scope']}")
    lines.extend(["", f"Schedule per order {limits['timeout_minutes']} Minutes.",
                  f"Maximal {limits['max_review_rounds']} Review rounds and "
                  f"{limits['max_repair_attempts']} Repair tests."])
    if limits["budget_usd"] is not None:
        lines.append(f"Planning budget {limits['budget_usd']} USD. Without cost measurement, pause.")
    yield FACTORY / "skills/project-routing/SKILL.md", "\n".join(lines) + "\n"


def synchronize(write=False):
    changed = []
    for path, content in resources():
        if not path.exists() or path.read_text() != content:
            changed.append(str(path.relative_to(ROOT)))
            if write:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(content)
    return changed


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    changes = synchronize(args.write)
    print("\n".join(changes) or "Profiles and Warp Files Match.")
    raise SystemExit(int(bool(changes) and not args.write))
