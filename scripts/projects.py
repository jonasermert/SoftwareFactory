"""Resolve only registered projects. Inspect a checkout without executing it."""
import argparse
import json
from pathlib import Path
import re
import subprocess

import yaml
from scripts.policy import ROOT

KINDS = {"warp-factory", "flutter-package", "flutter-app", "dart-package", "dart-app"}


def registry(path=ROOT / "config/projects.yaml"):
    items = yaml.safe_load(path.read_text())
    seen = set()
    for key, entry in items.items():
        repo = entry["repository"]
        if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", key) or not re.fullmatch(
                r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[a-zA-Z0-9][a-zA-Z0-9._-]*", repo):
            raise ValueError(f"Inadmissible target for {key}")
        if repo.lower() in seen or entry["type"] not in KINDS:
            raise ValueError(f"Dual target or unknown type for {key}")
        if not entry["scope"] or not entry["name"]:
            raise ValueError(f"Incomplete profile for {key}")
        if "directory" in entry and not re.fullmatch(r"[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*", entry["directory"]):
            raise ValueError(f"Invalid package folder for {key}")
        seen.add(repo.lower())
    return items


def project(key):
    items = registry()
    if key not in items:
        raise ValueError("Project is not registered")
    return items[key]


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args],
                                   text=True, stderr=subprocess.DEVNULL).strip()


def verify_origin(root, expected):
    if Path(git(root, "rev-parse", "--show-toplevel")).resolve() != root.resolve():
        raise ValueError("Checkout root required")
    for mode in ([], ["--push"]):
        urls = git(root, "remote", "get-url", *mode, "--all", "origin").splitlines()
        for url in urls:
            match = re.fullmatch(r"(?:https://github.com/|git@github.com:|ssh://git@github.com/)([^/]+/[^/]+)", url)
            if not match or match[1].removesuffix(".git").lower() != expected.lower():
                raise ValueError("Origin does not match the registered destination")
        if not urls:
            raise ValueError("Origin missing")


def package_root(root, item):
    base = root.resolve()
    path = base / item.get("directory", ".")
    if path.resolve() != path or not path.is_relative_to(base) or not path.is_dir():
        raise ValueError("Package folder missing or linked")
    return path


def inspect(root, item):
    if item["type"] == "warp-factory":
        definition = yaml.safe_load((root / "factory/factory.yaml").read_text())
        if definition["name"] != item["name"]:
            raise ValueError("Unexpected factory")
        return {"type": "warp-factory", "tests": len(list(root.glob("tests/test_*.py")))}
    root = package_root(root, item)
    for relative in item.get("required", []):
        path = (root / relative).resolve()
        if not path.is_relative_to(root.resolve()) or not path.is_file():
            raise ValueError(f"Project file missing or outside the project: {relative}")
    package = yaml.safe_load((root / "pubspec.yaml").read_text())
    deps = package.get("dependencies") or {}
    family = "flutter" if "flutter" in deps else "dart"
    kind = family + ("-app" if (root / "lib/main.dart").is_file()
                     or (family == "dart" and any(root.glob("bin/*.dart"))
                         and package.get("publish_to") == "none") else "-package")
    if item["type"] != kind or item["name"] != package["name"]:
        raise ValueError("Project type or package name does not match")
    return {"type": kind, "directory": item.get("directory", "."),
            "sdk": package.get("environment"), "dependencies": sorted(deps),
            "tests": len(list(root.glob("test/**/*_test.dart"))),
            "layout": sorted(p.name for p in (root / "lib").glob("*") if p.is_dir()),
            "platforms": [p for p in ("android", "ios", "web", "linux", "macos", "windows")
                          if (root / p).is_dir()]}


def identify(key, root):
    item = project(key)
    verify_origin(root, item["repository"])
    return {"repository": item["repository"], "head": git(root, "rev-parse", "HEAD"),
            **inspect(root, item)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("project", choices=registry())
    parser.add_argument("checkout", type=Path)
    args = parser.parse_args()
    print(json.dumps(identify(args.project, args.checkout), indent=2))
