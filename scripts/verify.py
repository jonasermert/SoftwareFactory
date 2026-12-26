"""Offline release package verification and optional manual acceptance record."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import sys
import sqlite3
from zipfile import BadZipFile, ZipFile

from scripts.policy import ROOT
from scripts.projects import git

CHECKS = ("browser", "macos", "raspberry-pi", "warp", "campaign")
REQUIRED_WEB = {"index.html", "factory.js", "Dashboard.js", "Status.js", "shared.js",
                "assets/index.css", "factory.svg", "version.json", "NOTICES.md",
                "fonts/Geist.ttf", "fonts/GeistMono.ttf", "fonts/OFL.txt"}


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def inspect_bundle(folder, head, version):
    """Check exact membership, hashes and web resources without executing binaries."""
    if not folder.is_dir():
        raise ValueError("Package folder missing")
    files = set()
    for path in folder.iterdir():
        if path.is_symlink() or not path.is_file():
            raise ValueError("Only regular files allowed in the package")
        files.add(path.name)
    manifest = json.loads((folder / "manifest.json").read_text())
    if (not isinstance(manifest, dict) or manifest.get("status") != "candidate"
            or manifest.get("version") != version or manifest.get("head") != head):
        raise ValueError("Version, commit or candidate status is not correct")
    binary = manifest.get("binary")
    if not isinstance(binary, str) or not re.fullmatch(r"factory-[a-z0-9]+-[A-Za-z0-9_]+", binary):
        raise ValueError("Invalid CLI filename")
    archive = f"dashboard-{version}.zip"
    required = {binary, archive, "manifest.json", "RELEASE.md"}
    if files != required | {"SHA256SUMS"}:
        raise ValueError("Unexpected or missing package files")
    hashes = {}
    for line in (folder / "SHA256SUMS").read_text().splitlines():
        checksum, _, name = line.partition("  ")
        if name not in required or name in hashes or not re.fullmatch("[0-9a-f]{64}", checksum):
            raise ValueError("Invalid or double checksum line")
        hashes[name] = checksum
    if set(hashes) != required:
        raise ValueError("Incomplete checksums")
    for name in sorted(required):
        path = folder / name
        if not path.stat().st_size or digest(path) != hashes[name]:
            raise ValueError(f"File verification failed: {name}")
    with ZipFile(folder / archive) as web:
        seen = set()
        total = 0
        for member in web.infolist():
            name = member.filename
            total += member.file_size
            if (name in seen or PurePosixPath(name).is_absolute() or "\\" in name
                    or ".." in name.split("/") or total > 512 * 1024 * 1024
                    or (member.external_attr >> 16) & 0o170000 == 0o120000):
                raise ValueError("Invalid web archive structure")
            if member.file_size > 0:
                seen.add(name)
        if not REQUIRED_WEB <= seen or web.testzip() is not None:
            raise ValueError("Web Archive incomplete or damaged")
    return {"head": head, "version": version, "bundle": digest(folder / "SHA256SUMS"),
            "integrity": "passed"}


def acceptance(result, evidence):
    record = {**{k: result[k] for k in ("head", "version", "bundle")},
              "checks": {name: {"status": "pending", "evidence": ""} for name in CHECKS}}
    if evidence is not None:
        if not isinstance(evidence, dict) or any(
                evidence.get(key) != record[key] for key in ("head", "version", "bundle")):
            raise ValueError("Acceptance belongs to another package")
        record = evidence
    checks = record.get("checks")
    if not isinstance(checks, dict) or set(checks) != set(CHECKS):
        raise ValueError("Invalid acceptance list")
    pending, failed = [], []
    for key in CHECKS:
        check = checks[key]
        if not isinstance(check, dict) or check.get("status") not in ("pending", "passed", "failed"):
            raise ValueError(f"Invalid status for {key}")
        note = check.get("evidence")
        if not isinstance(note, str) or (check["status"] != "pending" and not note.strip()):
            raise ValueError(f"Lack of evidence for {key}")
        if check["status"] == "pending":
            pending.append(key)
        elif check["status"] == "failed":
            failed.append(key)
    if checks["campaign"]["status"] == "passed":
        from scripts.pilot import release_proof
        proof = release_proof()
        if not proof or checks["campaign"]["evidence"] != proof:
            raise ValueError("Current, complete pilot proof missing")
    return {**result, "pending": pending, "failed": failed,
            "readyForReview": not pending and not failed}, record


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("folder", type=Path)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--template", type=Path)
    group.add_argument("--evidence", type=Path)
    parser.add_argument("--require-ready", action="store_true")
    args = parser.parse_args()
    try:
        version = (ROOT / "VERSION").read_text().strip()
        checked = inspect_bundle(args.folder, git(ROOT, "rev-parse", "HEAD"), version)
        evidence = json.loads(args.evidence.read_text()) if args.evidence else None
        result, record = acceptance(checked, evidence)
        if args.template:
            if args.template.resolve().is_relative_to(args.folder.resolve()):
                raise ValueError("Save acceptance outside the package")
            with args.template.open("x", encoding="utf-8") as file:
                json.dump(record, file, indent=2)
                file.write("\n")
        print(json.dumps(result, indent=2))
        return 2 if args.require_ready and not result["readyForReview"] else 0
    except (ValueError, OSError, sqlite3.Error, BadZipFile, RuntimeError) as error:
        print(f"Test blocked: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
