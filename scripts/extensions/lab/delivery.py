"""Verify a separately signed manifest before preparing local distribution archives."""
import argparse
from datetime import date
import hashlib
import json
from pathlib import Path
import re
import tempfile
import zipfile

from .b391 import exclude, verify


def prepare(root, manifest, signature, keyring, identity, commit, destination):
    raw = Path(manifest).read_bytes()
    if len(raw)>1_000_000:
        raise ValueError("Manifesto too big")
    trusted = json.loads(Path(keyring).read_text(encoding="utf-8"))
    sig = Path(signature).read_bytes()
    status = verify(identity,trusted,raw.hex(),sig.hex())
    if status!="match":
        raise ValueError("Signature: "+status)
    spec = json.loads(raw)
    if not re.fullmatch("[a-f0-9]{40}",commit) or spec["commit"]!=commit or spec["signer"]!=identity:
        raise ValueError("Commit or Identity")
    if date.fromisoformat(spec["expires"])<date.today():
        raise ValueError("Expired")
    if not spec["instructions"].strip() or not spec["files"]:
        raise ValueError("Transfer incomplete")
    root = Path(root).resolve(strict=True)
    names = set()
    destination = Path(destination)
    if destination.exists() or destination.is_symlink():
        raise FileExistsError(destination)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        staged = Path(tmp)/"candidate.zip"
        with zipfile.ZipFile(staged,"x") as archive:
            archive.writestr("manifest.json",raw)
            archive.writestr("manifest.sig",sig)
            for item in spec["files"]:
                source = item["path"]
                parts = (item["store"],item["locale"],Path(source).name)
                if (exclude([source]) or not all(re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]*",v)
                                                  and not v.endswith(".") for v in parts)):
                    raise ValueError("File or group blocked")
                path = (root/source).resolve(strict=True)
                name = "/".join(parts)
                if (not path.is_relative_to(root) or path.relative_to(root).as_posix()!=source
                    or not path.is_file() or name.casefold() in names):
                    raise ValueError("Path or collision")
                names.add(name.casefold())
                h = hashlib.sha256()
                with path.open("rb") as stream, archive.open(name,"w",force_zip64=True) as out:
                    while block:=stream.read(1024*1024):
                        h.update(block)
                        out.write(block)
                if h.hexdigest()!=item["sha256"]:
                    raise ValueError("Checksum total")
        with zipfile.ZipFile(staged) as check:
            if check.testzip():
                raise ValueError("Archive damaged")
        with staged.open("rb") as f:
            checksum = hashlib.file_digest(f,"sha256").hexdigest()
        # A link in the same filesystem publishes the complete file without replacing a previous handoff.
        destination.hardlink_to(staged)
    return dict(commit=commit,count=len(names),sha256=checksum)


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("root","manifest","signature","keyring","identity","commit","destination"):
        parser.add_argument(key)
    print(json.dumps(prepare(**vars(parser.parse_args()))))
