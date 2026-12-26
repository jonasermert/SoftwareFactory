"""Release planning, local build records and one explicit approval per publication."""
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import shutil
import tempfile
from threading import Event, Lock, Thread
import time
from uuid import uuid4
from zipfile import ZipFile, ZIP_DEFLATED

from scripts import release, release_github, repairs
from scripts.access import Denied
from scripts.dependencies import manifest, run_command, stage
from scripts.desktop_checkouts import git, inspect
from scripts.evidence import fresh_coverage, stamp, coverage_file
from scripts.github_api import Problem

ACTIONS = {"releaseList", "releasePlan", "releaseVersion", "releaseBuild", "releaseCancel",
           "releaseStatus", "releasePublish"}
TARGETS = {"web":"releaseWeb", "apk":"releaseApk", "windows":"releaseWindows"}
CHECKLIST = ["notes", "artifact", "approval"]
MAX_SIZE = 512 * 1024 * 1024


def digest(path):
    if path.is_symlink() or not path.is_file() or path.stat().st_size not in range(1, MAX_SIZE+1):
        raise Problem("artifact")
    result = sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024*1024), b""):
            result.update(chunk)
    return result.hexdigest()


def changelog(messages):
    groups = {}
    for message in messages:
        title = message.splitlines()[0][:240]
        section = ("Incompatible changes" if release.BREAKING.search(message) else
                   "Functions" if release.FEATURE.match(title) else
                   "Error corrections" if re.match(r"fix(?:\([^)]+\))?:", title) else "Other amendments")
        groups.setdefault(section, []).append("- "+title)
    return "\n\n".join("## "+name+"\n"+"\n".join(lines) for name, lines in groups.items())[:12000]


def plan(host, key):
    link = host.links.links().get(key)
    project = host.store.projects.get(key)
    if not link or not project:
        raise Problem("missing")
    root = Path(link)
    row = inspect(root, host.store.projects, key)
    head = row["commit"]
    if row["changes"] or head == "(initial)":
        raise Problem("dirty")
    folder = Path(row["directory"])
    version = str(manifest(folder/"pubspec.yaml").get("version",""))
    if not release.VERSION.fullmatch(version):
        raise Problem("version")
    tags = git(root,"tag","--merged",head,"--list","--sort=-version:refname").splitlines()
    stable = [t for t in tags if re.fullmatch(r"v?\d+\.\d+\.\d+",t) and release.VERSION.fullmatch(t.lstrip("v"))]
    base = max(stable, key=lambda x:tuple(map(int,x.lstrip("v").split("."))), default=None)
    start = git(root,"rev-parse","--verify","refs/tags/"+base+"^{commit}") if base else None
    span = f"{start}..{head}" if start else head
    messages = [m.strip() for m in git(root,"log","--no-merges","--format=%B%x00",span).split("\0") if m.strip()]
    if not messages:
        raise Problem("noChanges")
    suggested = version
    if base:
        build = "+"+version.split("+")[1] if "+" in version else ""
        proposed = release.bump(base.lstrip("v")+build, messages)
        if tuple(map(int,proposed.split("+")[0].split("."))) > tuple(map(int,version.split("+")[0].split("."))):
            suggested = proposed
    tag = "v"+suggested.split("+")[0]
    targets = [k for k in TARGETS if (folder/("android" if k=="apk" else k)).is_dir()
               and (k!="windows" or os.name=="nt")]
    if project["type"]=="flutter-package":
        targets = ["package"]
    info = dict(key=key, repository=project["repository"], repositoryId=project.get("id"),
                branch=row["branch"], head=head, base=base, start=start, version=version,
                suggested=suggested, tag=tag, changes=len(messages), notes=changelog(messages),
                targets=targets, directory=str(folder))
    info["fingerprint"] = sha256(json.dumps(info,sort_keys=True).encode()).hexdigest()
    return info


def change_version(info):
    if info["version"] == info["suggested"]:
        raise Problem("version")
    path = Path(info["directory"])/"pubspec.yaml"
    before, _ = repairs.read(path)
    pattern = r"(?m)^version:[ \t]*['\"]?" + re.escape(info["version"]) + r"['\"]?([ \t]*(?:#.*)?\r?)$"
    text, count = re.subn(pattern, lambda m: "version: "+info["suggested"]+m[1],before.decode())
    if count != 1:
        raise Problem("manifest")
    repairs.replace(path,before,text.encode())


def pack(work, target, out):
    if target=="apk":
        src = work/"build/app/outputs/flutter-apk/app-release.apk"
        if src.resolve()!=src or not src.is_file():
            raise Problem("artifact")
        shutil.copyfile(src,out)
        return
    if target=="web":
        folder = work/"build/web"
        if not (folder/"index.html").is_file():
            raise Problem("artifact")
    elif target=="windows":
        folder = work/"build/windows/x64/runner/Release"
        if not any(folder.glob("*.exe")):
            raise Problem("artifact")
    else:
        folder = work
    with ZipFile(out,"w",compression=ZIP_DEFLATED) as z:
        for path in sorted(folder.rglob("*")):
            rel = path.relative_to(folder)
            if target=="package" and rel.parts[0] not in ("lib","pubspec.yaml","README.md","CHANGELOG.md","LICENSE"):
                continue
            if path.resolve()!=path:
                raise Problem("artifact")
            if path.is_file():
                z.write(path,rel.as_posix())


class ReleaseManager:
    def __init__(self, host):
        self.host = host
        self.root = host.store.state/"release-builds"
        self.lock = Lock()
        self.thread = None
        self.cancel = Event()
        self.job = {}
        self.owner = None

    def close(self):
        self.cancel.set()
        if self.thread:
            self.thread.join(3)

    def artifact(self, ident, user):
        if user["role"] != "admin" or not re.fullmatch("[0-9a-f]{32}", ident):
            raise Denied()
        directory = self.root/ident
        if directory.is_symlink() or self.root.is_symlink():
            raise Denied()
        metadata = directory/"record.json"
        if metadata.is_symlink() or metadata.stat().st_size>65536:
            raise Denied()
        saved = json.loads(metadata.read_text(encoding="utf-8"))
        if (saved.get("key") not in self.host.links.links() or saved.get("id") != ident
                or not re.fullmatch(r"[a-z0-9-]+-v\d+\.\d+\.\d+-(?:web|windows|apk|package)\.(?:zip|apk)",
                                    saved.get("file") or "")):
            raise Denied()
        file = directory/saved["file"]
        if digest(file) != saved["sha256"]:
            raise Problem("artifact")
        return file

    def history(self, key):
        records = []
        if self.root.is_dir():
            for path in sorted(self.root.glob("*/record.json"), key=lambda p:p.stat().st_mtime,reverse=True):
                try:
                    if path.is_symlink() or path.stat().st_size>65536:
                        continue
                    data = json.loads(path.read_text(encoding="utf-8"))
                    if data.get("key")==key:
                        records.append(data)
                except (OSError,ValueError,AttributeError):
                    continue
                if len(records)>=15:
                    break
        return records

    def record(self):
        folder = self.root/self.job["id"]
        summary = {k:self.job.get(k) for k in ("id","key","head","tag","target","state","created","file",
                                              "sha256","size","url","error","draftId","proof")}
        if folder.is_dir():
            temp = folder/"record.tmp"
            temp.write_text(json.dumps(summary),encoding="utf-8")
            os.replace(temp,folder/"record.json")

    def progress(self, state, **values):
        self.job = dict(self.job,state=state,**values)

    def verify(self, job):
        if not self.host.tools or self.cancel.is_set():
            raise Problem("cancelled")
        current = plan(self.host, job["key"])
        if current["fingerprint"] != job["fingerprint"]:
            raise Problem("changed")
        if job.get("sha256") and digest(self.root/job["id"]/job["file"]) != job["sha256"]:
            raise Problem("artifact")
        return current

    def build(self):
        job = self.job
        target = job["target"]
        folder = self.root/job["id"]
        try:
            folder.mkdir(parents=True)
            self.record()
            with tempfile.TemporaryDirectory(prefix="factory-release-") as tmp:
                work = Path(tmp).resolve()
                stage(Path(job["directory"]), work)
                if (work/"build").exists() or (work/".dart_tool").exists():
                    raise Problem("generated")
                if not (work/"pubspec.lock").is_file() and target!="package":
                    raise Problem("lockfile")
                commands = ["syncLock" if job["offline"] else "releaseGet","analyze","coverage"]
                if target=="package" and not (work/"pubspec.lock").exists():
                    commands[0] = "packageGetOffline" if job["offline"] else "packageGet"
                if target in TARGETS:
                    commands.append(TARGETS[target])
                for mode in commands:
                    if self.cancel.is_set():
                        raise Problem("cancelled")
                    self.progress(mode)
                    before = stamp(coverage_file(work)) if mode=="coverage" else None
                    if not run_command(mode,work,self.cancel):
                        raise Problem("failed")
                    if mode=="coverage":
                        self.progress(mode,coverage=fresh_coverage(work,before,0))
                    self.progress(mode,passed=self.job["passed"]+[mode])
                self.progress("packing")
                suffix = "apk" if target=="apk" else "zip"
                file = f'{job["key"]}-{job["tag"]}-{target}.{suffix}'
                artifact = folder/file
                pack(work,target,artifact)
                checksum = digest(artifact)
                from scripts.artifact_proof import build
                proof = build(self.job, work, file, checksum)
                (folder/"proof.json").write_text(json.dumps(proof), encoding="utf-8")
                self.progress("packing", proof=proof["checksum"])
            self.verify(job)
            self.progress("ready",file=file,size=artifact.stat().st_size,sha256=checksum,
                          path=str(artifact) if self.host.desktop else None)
        except Exception as exc:
            self.progress("failed",step=self.job["state"],error=str(exc) if isinstance(exc,Problem) else "build")
        finally:
            self.record()

    def publish(self, job, notes):
        try:
            def verify():
                self.verify(job)
                with self.host.store.access.transaction() as db:
                    valid = db.execute("""SELECT 1 FROM sessions s JOIN accounts a ON a.name=s.name
                        WHERE s.id=? AND s.expires>? AND a.role='admin' AND a.enabled=1""",
                        (self.owner,time.time())).fetchone()
                    if not valid:
                        raise Problem("session")
            verify()
            client = release_github.client_for(self.host,job["key"])
            url = release_github.publish(client,job,self.root/job["id"]/job["file"],notes,self.progress,verify)
            self.progress("published",url=url)
        except Exception as exc:
            self.progress("publishFailed",step=self.job["state"],error=str(exc) if isinstance(exc,Problem) else "network")
        finally:
            self.record()

    def handle(self, data, user):
        if user["role"]!="admin":
            raise Denied()
        action = data["action"]
        if action=="releaseList":
            links = self.host.links.links()
            return dict(projects=[dict(key=k,repository=p["repository"]) for k,p in self.host.store.projects.items()
                                  if k in links and p["type"].startswith("flutter-")],tools=self.host.tools,
                        active=self.job.get("key") if self.owner==user.get("sid") else None)
        key = data.get("key")
        if not isinstance(key,str) or key not in self.host.links.links():
            raise Problem("missing")
        if action=="releasePlan":
            result = dict(history=self.history(key))
            try:
                result["plan"] = plan(self.host,key)
            except Problem as exc:
                result["issue"] = str(exc)
            if self.owner == user.get("sid") and self.job.get("key") == key:
                result["job"] = self.job
            return result
        if not self.host.tools:
            raise Denied()
        with self.lock:
            busy = self.thread and self.thread.is_alive()
            if action in ("releaseVersion","releaseBuild"):
                if busy or self.host.checks.active:
                    raise Problem("busy")
                info = plan(self.host,key)
                if data.get("fingerprint")!=info["fingerprint"]:
                    raise Problem("changed")
                if action=="releaseVersion":
                    change_version(info)
                    return {"updated":True}
                if info["suggested"]!=info["version"] or data.get("target") not in info["targets"]:
                    raise Problem("version")
                self.cancel.clear()
                self.owner = user["sid"]
                self.job = dict(info,id=uuid4().hex,created=datetime.now(timezone.utc).isoformat(timespec="seconds"),
                                state="copy",passed=[],target=data["target"],offline=data.get("offline") is True)
                self.thread = Thread(target=self.build,daemon=True)
                self.thread.start()
            elif not self.job or key!=self.job["key"] or data.get("id")!=self.job["id"] or self.owner!=user["sid"]:
                raise Problem("invalid")
            elif action=="releaseCancel":
                if self.job["state"] not in ("copy","syncLock","releaseGet","packageGet","packageGetOffline",
                                              "analyze","coverage","packing",*TARGETS.values()):
                    raise Problem("invalid")
                self.cancel.set()
            elif action=="releasePublish":
                notes = data.get("notes")
                if (busy or self.job["state"]!="ready" or data.get("checks")!=CHECKLIST or
                        data.get("confirm")!=self.job["repository"]+"@"+self.job["tag"] or
                        data.get("sha256")!=self.job["sha256"] or not isinstance(notes,str)
                        or not 1<=len(notes.strip())<=12000):
                    raise Problem("approval")
                self.verify(self.job)
                self.progress("github")
                self.thread = Thread(target=self.publish,args=(self.job,notes.strip()),daemon=True)
                self.thread.start()
            elif action!="releaseStatus":
                raise Problem("invalid")
            return dict(job=self.job)
