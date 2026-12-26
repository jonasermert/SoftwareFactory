"""Bounded host diagnostics. Never invoke a tool or return its location."""
import json
import os
from pathlib import Path

from scripts import desktop_checks


def consistent_sdk():
    binary = Path(desktop_checks.flutter())
    root = os.getenv("FLUTTER_ROOT")
    if not root or Path(root).resolve() == binary.parent.parent:
        return True
    versions = []
    for sdk in (binary.parent.parent, Path(root)):
        meta = sdk / "bin/cache/flutter.version.json"
        if not meta.is_file() or meta.stat().st_size > 65536:
            return False
        data = json.loads(meta.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            return False
        version = data.get("frameworkVersion")
        if not isinstance(version, str) or not version.strip():
            return False
        versions.append(version)
    return versions[0] == versions[1]


def cache_size(folder, limit=20000):
    """Stop at a fixed entry count and skip links, junctions and special files."""
    stack = [folder]
    size = 0
    while stack:
        current = stack.pop()
        with os.scandir(current) as entries:
            for entry in entries:
                limit -= 1
                if limit < 0:
                    return size, False
                if entry.is_symlink() or getattr(os.path, "isjunction", lambda _: False)(entry.path):
                    continue
                if entry.is_dir(follow_symlinks=False):
                    stack.append(entry.path)
                elif entry.is_file(follow_symlinks=False):
                    size += entry.stat(follow_symlinks=False).st_size
    return size, True


def cache_check():
    try:
        raw = os.getenv("PUB_CACHE")
        if not raw:
            raw = (Path(os.environ.get("LOCALAPPDATA", "")) / "Pub/Cache" if os.name == "nt"
                   else Path.home() / ".pub-cache")
        folder = Path(raw) / "hosted"
        if not folder.is_absolute() or not folder.is_dir():
            return False, "No local hosted cache found. Check PUB_CACHE and run flutter pub get in the project."
        size, complete = cache_size(folder)
        prefix = "" if complete else "mindestens "
        return size > 0, f"Hosted cache · {prefix}{size} Bytes. Check project dependencies with flutter pub get."
    except (OSError, RuntimeError):
        return False, "Cache not readable. access rights; and PUB_CACHE check."
