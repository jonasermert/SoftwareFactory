"""Mirror a locked pub archive and inspect pinned Git objects without running project code."""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile
import urllib.request

import yaml

from scripts.desktop_checkouts import git
from scripts.reference_projects import DEFAULT, unique_fields

ARCHIVE = "path-1.9.1.tar.gz"
DIGEST = "75cca69d1490965be98c73ceaea117e8a04dd21217b37b292c9ddbec0d955bc5"
LIMIT = 2 ** 20
MONO = "packages/url_launcher/url_launcher_"


def pins():
    return json.loads(DEFAULT.read_text(encoding="utf-8"), object_pairs_hook=unique_fields)


def verify(data):
    if hashlib.sha256(data).hexdigest() != DIGEST:
        raise ValueError("Checksum for path 1.9.1 is not true.")


def check_archive(path):
    with path.open("rb") as source:
        verify(source.read(LIMIT + 1))


def mirror(folder):
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / ARCHIVE
    if target.exists():
        check_archive(target)
        return
    with urllib.request.urlopen("https://pub.dev/api/archives/" + ARCHIVE, timeout=30) as response:
        data = response.read(LIMIT + 1)
    verify(data)
    # Publish only complete bytes. A concurrent writer cannot replace an existing file.
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        staging = Path(temp) / ARCHIVE
        staging.write_bytes(data)
        target.hardlink_to(staging)


def check_tree(root, role, commit):
    if git(root, "rev-parse", "HEAD") != commit:
        raise ValueError("Deviating Commit")

    def read(path):
        size = int(git(root, "cat-file", "-s", commit + ":" + path))
        if not 0 < size <= 262144:
            raise ValueError("Invalid file size")
        return git(root, "cat-file", "blob", commit + ":" + path)

    def manifest(prefix, name):
        data = yaml.safe_load(read(prefix + "pubspec.yaml"))
        if not isinstance(data, dict) or data.get("name") != name:
            raise ValueError("False manifest")
        return data

    if role == "monorepo":
        interface = "url_launcher_platform_interface"
        manifest(MONO + "platform_interface/", interface)
        for platform in ("web", "windows"):
            data = manifest(MONO + platform + "/", "url_launcher_" + platform)
            deps = data.get("dependencies")
            if not isinstance(deps, dict) or interface not in deps:
                raise ValueError("Lack of shared dependency")
    elif role == "windows":
        manifest("", "windows_sample")
        if "wWinMain" not in read("windows/runner/main.cpp"):
            raise ValueError("Windows entry is missing")
        read("lib/main.dart")
    else:
        raise ValueError("Unknown role")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--offline", action="store_true")
    args = parser.parse_args()
    try:
        if args.offline:
            check_archive(args.folder / ARCHIVE)
        else:
            mirror(args.folder)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
    print(ARCHIVE, DIGEST)


if __name__ == "__main__":
    main()
