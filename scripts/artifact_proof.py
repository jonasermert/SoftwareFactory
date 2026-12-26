"""Offline release evidence. No source paths, raw logs or package URLs."""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import re
import yaml
from scripts.desktop_checks import flutter
from scripts.github_api import Problem
from scripts.ops_core import require,card
from scripts.access import Denied
from scripts.work_orders import digest


def tools():
    result={"python":platform.python_version()}
    try:
        version=Path(flutter()).parent/"cache/flutter.version.json"
        data=json.loads(version.read_text(encoding="utf-8"))
        for k in ("frameworkVersion","dartSdkVersion"):
            v=data.get(k,"")
            if re.fullmatch(r"[0-9][0-9a-zA-Z.+-]{0,60}",v):
                result[k]=v
    except (Problem,OSError,ValueError,TypeError):
        pass
    return result


def inventory(folder):
    packages=[]
    locks={}
    for filename in ("pubspec.lock","package-lock.json"):
        path=folder/filename
        if not path.is_file() or path.is_symlink() or path.stat().st_size>8_000_000:
            continue
        raw=path.read_bytes()
        locks[filename]=hashlib.sha256(raw).hexdigest()
        data=json.loads(raw) if filename.endswith("json") else yaml.safe_load(raw)
        for key,item in data["packages"].items():
            key=key.split("node_modules/")[-1]
            v=str(item.get("version",""))
            if re.fullmatch(r"(?:@[a-zA-Z0-9_-]+/)?[a-zA-Z0-9_-][a-zA-Z0-9_.-]*",key) and re.fullmatch(
                    r"[0-9]+(?:\.[0-9]+){1,3}(?:[-+][0-9a-zA-Z.-]+)?",v):
                packages.append(dict(package=key,version=v,lock=filename))
    return locks,packages


def build(job,folder,filename,checksum):
    locks,packages=inventory(folder)
    versions=tools()
    reports=[]
    for step in job["passed"]:
        if step not in ("syncLock","releaseGet","packageGetOffline","packageGet","analyze","coverage",
                        "releaseWeb","releaseApk","releaseWindows"):
            continue
        report=dict(step=step,commit=job["head"],result="passed")
        reports.append(dict(report,sha256=digest(report)))
    missing=[k for k in ("frameworkVersion","dartSdkVersion") if k not in versions]
    if not packages:
        missing.append("Parts list")
    body=dict(schema="factory.artifact.v1",commit=job["head"],target=job["target"],file=filename,
              sha256=checksum,tools=versions,locks=locks,packages=packages,reports=reports,missing=missing)
    return dict(body,checksum=digest(body))


def verify(data,path,commit):
    from scripts.release_manager import digest as file_hash
    require(data["schema"]=="factory.artifact.v1" and data["checksum"]==digest(
        {k:v for k,v in data.items() if k!="checksum"}))
    require(data["commit"]==commit and re.fullmatch("[a-f0-9]{40}",commit))
    require(path.name==data["file"] and file_hash(path)==data["sha256"])
    require(data["packages"] and data["locks"] and not data["missing"])
    require(all(data["tools"].get(k) for k in ("frameworkVersion","dartSdkVersion","python")))
    require({"coverage","analyze"}<={r["step"] for r in data["reports"]})
    for r in data["reports"]:
        require(r["commit"]==commit and r["result"]=="passed" and
                r["sha256"]==digest({k:v for k,v in r.items() if k!="sha256"}))


def panel(c):
    c.access(admin=True)
    require(not c.op)
    manager=c.store.overview.releases
    for job in manager.history(c.key):
        try:
            path=manager.artifact(job["id"],c.user)
            source=path.parent/"proof.json"
            require(not source.is_symlink() and source.stat().st_size<=8_000_000)
            proof=json.loads(source.read_text(encoding="utf-8"))
            require(proof["checksum"]==job.get("proof"))
            if proof["missing"]:
                yield card(job["file"],"Open · Missing metadata",*proof["missing"])
                continue
            verify(proof,path,job["head"])
            yield card(job["file"],"Passed offline test",job["head"],job["sha256"],
                       f"{len(proof['packages'])} Packages",export=json.dumps(proof,indent=2))
        except (Problem,Denied,OSError,ValueError,KeyError,TypeError):
            yield card("Open · Detection missing, incomplete or modified",
                       str(job.get("id",""))[:32])


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("manifest",type=Path)
    parser.add_argument("artifact",type=Path)
    parser.add_argument("commit")
    args=parser.parse_args()
    try:
        data=json.loads(args.manifest.read_text(encoding="utf-8"))
        verify(data,args.artifact,args.commit)
    except (Problem,Denied,OSError,ValueError,KeyError,TypeError):
        parser.error("Evidence or file incomplete, reversed or modified.")
    print("OK")


if __name__=="__main__":
    main()
