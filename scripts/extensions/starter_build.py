"""Host-managed Flutter generation. Only a separate confirmation may publish a stage."""
import hashlib
from importlib import import_module
from importlib.util import find_spec
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile
import threading
import time

import yaml
from scripts.access import Denied
from scripts.project_terminal import environment, terminate
from .common import card, choice, digest, report, require
from .starter_diff import render
from .starter_options import current
from .starters import component, regular


def plugin(name):
    path="scripts.extensions.starter_"+name
    return import_module(path) if find_spec(path) else None


def host():
    sdk=Path(os.environ.get("FACTORY_FLUTTER_SDK",""))
    target=Path(os.environ.get("FACTORY_STARTER_ROOT",""))
    require(sdk.is_absolute() and target.is_absolute() and target.is_dir()
            and target.resolve()==target and regular(target),
            "FACTORY_FLUTTER_SDK and FACTORY_STARTER_ROOT Checking the host.")
    binary=sdk/"bin"/("flutter.bat" if os.name=="nt" else "flutter")
    require(binary.is_file() and regular(binary) and os.access(binary,os.X_OK)
            and (sdk/"packages/flutter/pubspec.yaml").is_file(),"Flutter SDK incomplete.")
    return binary.resolve(),target


def inventory(root):
    result={}
    for path in sorted(root.rglob("*")):
        require(regular(path) and path.resolve()==path,"Linked output.")
        if path.is_dir():
            continue
        require(path.is_file() and path.stat().st_nlink==1,"Invalid output file.")
        with path.open("rb") as stream:
            result[path.relative_to(root).as_posix()]=hashlib.file_digest(stream,"sha256").hexdigest()
    return result


class Build:
    def __init__(self,item,plan):
        self.item,self.plan=item,plan
        self.id=secrets.token_hex(16)
        self.state="running"
        self.stop=threading.Event()
        self.lock=threading.Lock()
        self.stage=None
        self.files={}
        self.error=""
        self.sdk={}
        self.receipt=None

    def execute(self,args,cwd):
        env=dict(environment(),FLUTTER_ROOT=str(self.binary.parent.parent),FLUTTER_SUPPRESS_ANALYTICS="true")
        deadline=time.monotonic()+180
        with tempfile.TemporaryFile() as output, subprocess.Popen(
                [str(self.binary),*args],cwd=cwd,env=env,stdin=subprocess.DEVNULL,
                stdout=output,stderr=subprocess.DEVNULL,shell=False,
                start_new_session=os.name!="nt",
                creationflags=subprocess.CREATE_NO_WINDOW if os.name=="nt" else 0) as process:
            while process.poll() is None:
                if self.stop.wait(.1) or time.monotonic()>deadline:
                    terminate(process)
                    raise Denied(400,"Cancellation or time limit.")
            require(not self.stop.is_set() and process.returncode==0,
                    "Flutter call failed · "+args[0])
            output.seek(0)
            return output.read(65536)

    def cleanup(self):
        if self.stage:
            self.stage.cleanup()
            self.stage=None

    def expire(self):
        with self.lock:
            if self.state=="ready":
                self.state="expired"
                self.cleanup()

    def run(self):
        try:
            self.binary,self.base=host()
            name=self.plan["package"]
            require(component(name),"Package name not allowed for this host.")
            self.stage=tempfile.TemporaryDirectory(prefix=".factory-",dir=self.base)
            temp=Path(self.stage.name)
            self.root=temp/name
            version=json.loads(self.execute(["--version","--machine"],temp))
            rev=version["frameworkRevision"]
            require(re.fullmatch("[a-f0-9]{40}",rev) and version["frameworkVersion"]
                    and rev==os.getenv("FACTORY_FLUTTER_REVISION",rev),"Testing the SDK audit.")
            self.sdk=dict(version=version["frameworkVersion"],revision=rev)
            self.execute(["create","--no-pub","--empty","--org",self.plan["organization"],
                          "--project-name",name,"--platforms",",".join(self.plan["platforms"]),name],temp)
            require(self.root.is_dir() and regular(self.root) and self.root.resolve()==self.root)
            inventory(self.root)
            for path,text in self.item["files"].items():
                dest=self.root/path
                dest.parent.mkdir(parents=True,exist_ok=True)
                dest.write_bytes(render(text,self.plan))
            for feature,module in (("routing","routing"),("offline","storage"),("tests","tests")):
                if feature in self.plan["features"]:
                    provider=plugin(module)
                    require(provider is not None,"Enlargement is missing · "+feature)
                    provider.install(self.root,self.plan)
            spec=yaml.safe_load((self.root/"pubspec.yaml").read_text(encoding="utf-8"))
            require(spec["name"]==name and spec["dependencies"]["flutter"]["sdk"]=="flutter")
            require((self.root/"lib/main.dart").is_file(),"lib/main.dart missing.")
            self.files=inventory(self.root)
            with self.lock:
                require(not self.stop.is_set(),"Cancelled.")
                self.state="ready"
                timer=threading.Timer(1800,self.expire)
                timer.daemon=True
                timer.start()
        except Exception as exc:
            with self.lock:
                self.state="cancelled" if self.stop.is_set() else "failed"
                self.error=exc.reason if isinstance(exc,Denied) else "Check SDK, template files and rights."
                self.cleanup()


def panel(c,ref,item):
    plan=current(c,ref)
    if not plan or not c.admin:
        return
    jobs=c.store.__dict__.setdefault("_starter_builds",{})
    key=(c.key,c.user["sid"],ref)
    job=jobs.get(key)
    token=digest(plan)
    active=c.ref==ref
    if active and c.op=="generate":
        require(c.fields["token"]==token and (not job or job.state not in ("running","ready")),
                "Draft modified or discarded before the previous run.")
        host()
        job=jobs[key]=Build(item,plan)
        c.after.append(threading.Thread(target=job.run,daemon=True))
    if job and active and c.op=="discard":
        with job.lock:
            require(c.fields["run"]==job.id and job.state in ("running","ready"))
            job.stop.set()
            if job.state=="ready":
                job.cleanup()
                job.state="verworfen"
    actions=[]
    if not job or job.state not in ("running","ready"):
        actions.append(choice("Isolated","generate",ref,{"token":token}))
    if job and job.state in ("running","ready"):
        actions.append(choice("Breaking off or discarding","discard",ref,{"run":job.id}))
    yield card("Flutter project · "+plan["package"],job.state if job else "Not yet launched",
               job.error if job else None,"Get status via updates · Preview 30 Minutes",actions=actions)
    if job and job.state in ("ready","Acquisition"):
        yield report("Generation · "+job.plan["package"],dict(run=job.id,sdk=job.sdk,files=job.files),
                     job.sdk["version"],f"{len(job.files)} Files",*list(job.files)[:20])
        if job.plan!=plan:
            yield card("Draft modified · Renew the preview")
            return
        for module in ("publish","provenance"):
            extra=plugin(module)
            if extra:
                yield from extra.panel(c,ref,job)
