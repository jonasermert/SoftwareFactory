"""Read the requested object in a private local clone, never in the developer tree."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
from scripts.projects import registry,package_root
from scripts.desktop_checkouts import git
from scripts.github_api import Problem
from scripts.runtime_profile import capture
from scripts.ops_core import require,check,CHECKS,card,finish
from scripts.work_orders import digest
from scripts.stability import sha


def run(root,project,node,receipt,notify=None):
    info=registry()[project]
    head=sha(receipt["head"])
    require(receipt["checks"] and all(k in CHECKS for k in receipt["checks"]))
    require(root.is_absolute() and not root.is_symlink() and (root/".git").is_dir())
    require(Path(git(root,"rev-parse","--show-toplevel")).resolve()==root.resolve())
    require(re.fullmatch(r"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)"+
            re.escape(info["repository"])+r"(?:\.git)?",git(root,"remote","get-url","--all","origin"),re.I))
    require(git(root,"rev-parse","--verify",head+"^{commit}")==head)
    temp=Path(tempfile.mkdtemp(prefix="factory-isolated-"))
    clean=False
    try:
        private=temp/"source"
        env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
        env.update(GIT_CONFIG_NOSYSTEM="1",GIT_CONFIG_GLOBAL=os.devnull,GIT_TERMINAL_PROMPT="0",
                   GIT_NO_LAZY_FETCH="1",GIT_ALLOW_PROTOCOL="file")
        def invoke(*args):
            subprocess.run(["git","-c","core.hooksPath="+str(temp/"no-hooks"),*args],
                           cwd=temp,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL,env=env,timeout=60,check=True)
        invoke("clone","--local","--no-hardlinks","--no-checkout","--",str(root),str(private))
        invoke("-C",str(private),"checkout","--detach",head)
        require(git(private,"rev-parse","HEAD")==head)
        profile=capture(package_root(private,info))
        results={}
        for step in receipt["checks"]:
            start=time.time()
            try:
                ok=check(private,head,step)
            except Problem:
                ok=False
            results[step]=dict(ok=ok,start=start,end=time.time())
            if notify and notify(step,results[step]):
                break
            if not ok:
                break
    finally:
        try:
            shutil.rmtree(temp)
            clean=True
        except OSError:
            pass
    if len(results)<len(receipt["checks"]) and all(v["ok"] for v in results.values()):
        require(clean,"Cleaning failed.")
        return None
    report=dict(run=receipt["id"],node=node,commit=head,order=receipt["sha"],profile=profile,
                results=results,clean=clean)
    return dict(report=report,sha256=digest(report))


def valid_step(step):
    require(set(step)=={"ok","start","end"} and type(step["ok"]) is bool)
    require(all(type(step[k]) in (int,float) for k in ("start","end"))
            and 0<=step["start"]<=step["end"]<4102444800)


def verify(job,packet,node):
    report=packet["report"]
    require(set(report)=={"run","node","commit","order","profile","results","clean"} and type(report["clean"]) is bool)
    require(report["run"]==job["id"] and report["node"]==job["node"] and report["commit"]==job["head"]
            and report["order"]==job["sha"] and digest(report)==packet["sha256"])
    profile=report["profile"]
    require(set(profile)=={"os","arch","tools","schema","locks","sha256"} and profile["schema"]=="factory.environment.v1")
    require(profile["sha256"]==digest({k:v for k,v in profile.items() if k!="sha256"}))
    require(profile["os"]==node["os"] and {"x86_64":"amd64","aarch64":"arm64"}.get(
        profile["arch"].lower(),profile["arch"].lower())==node["arch"])
    require(set(profile["tools"])<={"git","python","dartSdkVersion","frameworkVersion"}
            and profile["tools"]["git"]==node["sdks"]["git"])
    require(all(re.fullmatch(r"[0-9][0-9a-zA-Z.+-]{0,60}",v) for v in profile["tools"].values()))
    require(set(profile["locks"])<={"pubspec.lock","package-lock.json","yarn.lock","pnpm-lock.yaml","poetry.lock"}
            and all(re.fullmatch("[0-9a-f]{64}",v) for v in profile["locks"].values()))
    results=report["results"]
    require(results and set(results)==set(job["checks"][:len(results)]))
    for k in job["checks"][:len(results)]:
        valid_step(results[k])
    flags=[results[k]["ok"] for k in job["checks"][:len(results)]]
    require(all(flags[:-1]) and (not flags[-1] or len(results)==len(job["checks"])))
    return report


def receive(r,job,node,packet):
    from scripts.scheduling import release
    report=verify(job,packet,node)
    existing=r.get("receipt",job["id"])
    if existing:
        require(existing==packet["sha256"])
        return {"ack":existing}
    require(job["state"]=="remote")
    job.update(results=report["results"],profile=report["profile"],clean=report["clean"],actual=0)
    r.save("receipt",job["id"],packet["sha256"])
    release(r,job)
    finish(r,job,"passed" if all(v["ok"] for v in job["results"].values()) else "failed")
    return {"ack":packet["sha256"]}


def panel(c):
    require(not c.op)
    for job in c.all("run"):
        if job.get("node"):
            checksum=c.get("receipt",job["id"])
            yield card(job["id"],job["node"],job["head"],job["state"],checksum or "Confirmation pending",
                       "Adjusted" if job.get("clean") else "Check for clean-up",
                       *[k+(" ✓" if v["ok"] else " ×") for k,v in job["results"].items()])
