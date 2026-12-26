"""Session-bound CLI commands for both transports. No shell or client paths."""
from scripts import cli_contract as contract
from scripts.terminal_output import filtered_lines, redact
import os
import hashlib
from pathlib import Path
import re
import secrets
import sqlite3
from contextlib import closing
import signal
import subprocess
import threading
import time

from scripts.access import Denied, audit
from scripts.projects import package_root, verify_origin
from scripts.work_orders import checkout

try:
    from scripts import cli_generate
except ImportError:
    cli_generate = None
try:
    from scripts import cli_quality
except ImportError:
    cli_quality = None

COMMANDS = ("--version", "--help", "info", "info --format json", "config validate",
            "build list", "build list --format json", "assets list", "assets check")
MAX_OUTPUT = 32768
TTL = 600


def require(ok, message="Invalid terminal request."):
    if not ok:
        raise Denied(400, message)


def executable():
    path = Path(os.environ.get("FACTORY_CLI", ""))
    if (path.is_absolute() and path.is_file() and os.access(path, os.X_OK)
            and path.suffix.lower() not in (".cmd", ".bat", ".ps1")
            and (os.name != "nt" or path.suffix.lower() == ".exe")):
        try:
            resolved = path.resolve(strict=True)
            expected = os.getenv("FACTORY_CLI_SHA256")
            if expected is not None:
                if not re.fullmatch(r"[a-fA-F0-9]{64}", expected):
                    return None
                with resolved.open("rb") as stream:
                    if hashlib.file_digest(stream, "sha256").hexdigest() != expected.lower():
                        return None
            return resolved
        except (OSError, RuntimeError):
            return None
    return None


def binary_key(path):
    if path:
        try:
            info = path.stat()
            return path, info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns
        except OSError:
            pass
    return None


def environment():
    keys = {"PATH", "HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "SYSTEMROOT",
            "WINDIR", "TEMP", "TMP", "TMPDIR", "LANG", "LC_ALL", "PUB_CACHE",
            "FLUTTER_ROOT", "JAVA_HOME", "ANDROID_HOME", "ANDROID_SDK_ROOT", "COMSPEC"}
    return {**{k:v for k,v in os.environ.items() if k.upper() in keys},
            "NO_COLOR":"1", "CI":"true", "DART_SUPPRESS_ANALYTICS":"true"}


def parse(command, project):
    require(isinstance(command,str) and 0<len(command)<=160 and
            re.fullmatch(r"[a-z0-9_ -]+",command), "Use only shared CLI commands.")
    args = command.split()
    if args[:1] == ["cli"]:
        args = args[1:]
    if " ".join(args) in COMMANDS:
        return args, None
    if cli_generate and args[:1] == ["generate"]:
        return cli_generate.prepare(args, project)
    if cli_quality and cli_quality.allowed(args, project):
        return args, None
    raise Denied(400, "Command not in the catalog. Selecting a proposal.")


def terminate(process):
    if process.poll() is not None:
        return
    try:
        if os.name == "nt":
            tool = Path(os.environ["SystemRoot"])/"System32"/"taskkill.exe"
            subprocess.run([str(tool), "/PID", str(process.pid), "/T", "/F"],
                           capture_output=True, timeout=5, check=True)
        else:
            os.killpg(process.pid, signal.SIGKILL)
    except (OSError, subprocess.SubprocessError):
        process.kill()


class Job:
    def __init__(self, owner, project, args, preview):
        self.id = secrets.token_hex(16)
        self.owner, self.project, self.args = owner, project, args
        self.preview = preview
        self.lock = threading.Lock()
        self.process = None
        self.worker = None
        self.started = time.monotonic()
        self.finished = None
        self.state, self.output, self.code = "running", "", None
        self.stop = threading.Event()
        self.truncated = False
        self.revision = 0
        self.binary_key = None

    def append(self, text):
        with self.lock:
            self.output += redact(text)
            self.revision += 1
            if len(self.output)>MAX_OUTPUT:
                self.truncated = True
                self.output = self.output[-MAX_OUTPUT:]

    def result(self):
        with self.lock:
            detected = (contract.version(self.output) if self.args == ["--version"] and
                        self.state == "passed" and not self.truncated else None)
            return dict(id=self.id, project=self.project, command="cli "+" ".join(self.args),
                        schema=contract.SCHEMA, revision=self.revision, cliVersion=detected,
                        hint=contract.diagnostic(self.state,self.code), **contract.describe(self.args),
                        state=self.state, output=self.output, code=self.code, truncated=self.truncated,
                        elapsed=round((self.finished or time.monotonic())-self.started,1),
                        confirm=bool(self.preview and self.state=="preview"))

    def consume(self, pipe):
        with pipe:
            for line in filtered_lines(pipe):
                self.append(line)

    def run(self, binary, root, head):
        state, code = "failed", None
        try:
            if self.stop.is_set():
                state = "cancelled"
                return
            cwd = self.preview.stage(root,head) if self.preview else root
            with subprocess.Popen([str(binary), *self.args], cwd=cwd, env=environment(),
                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    shell=False, bufsize=0, start_new_session=os.name!="nt",
                    creationflags=subprocess.CREATE_NO_WINDOW if os.name=="nt" else 0) as process:
                self.process = process
                reader = threading.Thread(target=self.consume,args=(process.stdout,),daemon=True)
                reader.start()
                while process.poll() is None:
                    if self.stop.wait(.08) or time.monotonic()-self.started>600:
                        state = "cancelled" if self.stop.is_set() else "timeout"
                        terminate(process)
                        break
                code = process.wait()
                reader.join(timeout=2)
                if state=="failed" and code==0:
                    if self.preview:
                        summary = self.preview.collect()
                        require(redact(summary)==summary,"Preview may contain confidential values.")
                        self.append(summary)
                        state = "preview"
                    else:
                        state = "passed"
        except (OSError, ValueError, subprocess.SubprocessError, Denied) as exc:
            self.append("\n"+(exc.reason if isinstance(exc,Denied) else "CLI could not complete the order."))
        finally:
            if self.preview:
                try:
                    self.preview.cleanup()
                except OSError:
                    self.append("\nTemporary directory could not be removed.")
            with self.lock:
                self.state, self.code, self.finished = state, code, time.monotonic()
                self.revision += 1


def receipts(db, actor, project):
    """Only final status metadata. No command, output, or reusable approvals."""
    rows = db.execute("""SELECT created,target FROM audit WHERE actor=? AND action='cli.finish'
                        AND substr(target,1,length(?)+1)=?||'/' ORDER BY id DESC LIMIT 10""",
                      (actor,project,project))
    result = []
    for created, target in rows:
        parts = target.split("/")
        if (len(parts) != 4 or parts[0] != project or not re.fullmatch("[a-f0-9]{32}", parts[1])
                or parts[2] not in {"passed","failed","cancelled","timeout","preview","applied"}
                or not re.fullmatch(r"None|-?[0-9]{1,10}", parts[3])):
            continue
        result.append(dict(project=project, id=parts[1], state=parts[2],
                           code=None if parts[3]=="None" else int(parts[3]), at=created))
    return result


class Terminal:
    def __init__(self, store):
        self.store = store
        self.jobs = {}
        self.lock = threading.Lock()
        self.closed = threading.Event()
        self.monitor = None

    @staticmethod
    def authorized(db,owner):
        return db.execute("""SELECT 1 FROM sessions s JOIN accounts a USING(name)
            WHERE s.id=? AND s.name=? AND s.expires>? AND a.enabled=1 AND a.role='admin'""",
            (*owner,int(time.time()))).fetchone() is not None

    def _remove_expired(self,db):
        for key,job in list(self.jobs.items()):
            if (job.finished and time.monotonic()-job.finished>=TTL) or not self.authorized(db,job.owner):
                job.stop.set()
                if job.worker is not None and job.worker.is_alive():
                    job.worker.join(timeout=6)
                del self.jobs[key]

    def sweep(self):
        with self.lock:
            if not self.jobs:
                return
            try:
                uri = self.store.db.resolve().as_uri()+"?mode=ro"
                with closing(sqlite3.connect(uri,uri=True,timeout=1)) as db:
                    self._remove_expired(db)
            except (sqlite3.Error,OSError):
                for job in self.jobs.values():
                    job.stop.set()
                self.jobs.clear()

    def run_and_record(self, job, binary, root, head):
        job.run(binary, root, head)
        outcome = job.result()
        # Keep the final process outcome available in the admin audit log.
        # The command line, captured text and preview stay session-local.
        try:
            with closing(sqlite3.connect(self.store.db, timeout=1)) as db, db:
                audit(db, job.owner[1], "cli.finish",
                      f"{job.project}/{job.id}/{outcome['state']}/{outcome['code']}")
        except sqlite3.Error:
            # The process must never be retried because the receipt could not be written.
            job.append("\nConclusion could not be saved in the audit log.")

    def watch(self):
        while not self.closed.wait(1):
            self.sweep()
            with self.lock:
                if not self.jobs:
                    self.monitor = None
                    return

    def close(self):
        self.closed.set()
        with self.lock:
            for job in self.jobs.values():
                job.stop.set()
            for job in self.jobs.values():
                if job.worker is not None and job.worker.is_alive():
                    job.worker.join(timeout=6)

    def readiness(self, project, projects, binary):
        """Probe metadata only. Never invoke the configured CLI executable."""
        head = None
        reason = "Selecting a checkout."
        if project in projects:
            try:
                _,head = self.location(project)
                reason = "" if binary else "FACTORY_CLI check."
            except Denied as exc:
                reason = exc.reason
        write = bool(project in projects and cli_generate and cli_generate.enabled(project))
        checks = bool(project in projects and cli_quality and cli_quality.allowed(["check"],project))
        return dict(ready=bool(binary and head), verified=bool(head), commit=head,
                    package=self.store.projects[project].get("directory",".") if project in projects else None,
                    write=write, checks=checks, reason=reason)

    def location(self, project):
        profile = self.store.projects[project]
        path = self.store.overview.links.links().get(project)
        head = checkout(self.store.overview,project,profile)
        require(path and head, "Check checkout, origin and package.")
        try:
            root = Path(path).resolve()
            verify_origin(root,profile["repository"])
            folder = package_root(root,profile)
            spec = folder/"pubspec.yaml"
            require(spec.is_file() and not spec.is_symlink(),"Package missing.")
            return folder,head
        except (OSError,ValueError,subprocess.SubprocessError):
            raise Denied(400,"Working copy not verified.") from None

    def handle(self, data, user):
        if user["role"]!="admin":
            raise Denied()
        owner = (user["sid"],user["name"])
        op = data.get("op")
        require(op in ("list","start","poll","cancel","confirm"))
        links = self.store.overview.links.links()
        projects = sorted(k for k in links if k in self.store.projects and
                          self.store.projects[k].get("available",True) and
                          self.store.projects[k]["type"].startswith(("flutter-","dart-")))
        binary = executable()
        project = data.get("project")
        with self.lock:
            with self.store.access.transaction() as db:
                if self.closed.is_set() or not self.authorized(db,owner):
                    raise Denied()
                self._remove_expired(db)
                recent = receipts(db, owner[1], project) if op == "list" and project in projects else []
            if op=="list":
                extra = [cmd for module in (cli_generate,cli_quality) if module
                         for cmd in module.commands(project)]
                key = binary_key(binary)
                history = [j.result() for j in self.jobs.values()
                           if j.owner == owner and j.project == project and project in projects
                           and key and j.binary_key == key]
                detected = next((j["cliVersion"] for j in reversed(history) if j["cliVersion"]), None)
                observed = sorted({j["command"] for j in history
                                   if detected and j["state"] in ("passed", "preview", "applied")})
                return dict(projects=projects,configured=bool(binary),receipts=recent,
                            cliVersion=detected, observed=observed,
                            schema=contract.SCHEMA,
                            capabilities=[contract.describe(s.split()) for s in (*COMMANDS,*extra)],
                            readiness=self.readiness(project,projects,binary),
                            commands=["cli "+s for s in (*COMMANDS,*extra)],
                            jobs=[j.result() for j in self.jobs.values() if j.owner==owner and j.project==project and project in projects][-10:])
            require(project in projects,"First Link a Working Copy.")
            if op=="start":
                require(binary,"FACTORY_CLI Put on the compiled CLI.")
                args, preview = parse(data.get("command"),project)
                require(not any(j.project==project and not j.finished for j in self.jobs.values()),
                        "In this project, an order is already running.")
                if len(self.jobs)>=64:
                    oldest = next((k for k,j in self.jobs.items() if j.finished and j.state!="preview"),None)
                    if oldest:
                        del self.jobs[oldest]
                require(len(self.jobs)<64,"Terminal ausgelastet. Please try again later.")
                root,head = self.location(project)
                job = Job(owner,project,args,preview)
                job.binary_key = binary_key(binary)
                with self.store.access.transaction() as db:
                    if not self.authorized(db,owner):
                        raise Denied()
                    audit(db,user["name"],"cli.start",project+"/"+job.id+"/"+args[0])
                self.jobs[job.id] = job
                job.worker = threading.Thread(target=self.run_and_record,args=(job,binary,root,head),daemon=True)
                job.worker.start()
                if self.monitor is None:
                    self.monitor = threading.Thread(target=self.watch,daemon=True)
                    self.monitor.start()
                return job.result()
            ident=data.get("id")
            require(isinstance(ident,str))
            job = self.jobs.get(ident)
            if not job or job.owner!=owner or job.project!=project:
                raise Denied()
            if op=="cancel":
                job.stop.set()
            if op=="confirm":
                require(job.state=="preview" and job.preview and time.monotonic()-job.finished<300,
                        "Preview missing or expired.")
                require(not any(j.project==project and not j.finished for j in self.jobs.values()))
                root,head = self.location(project)
                with self.store.access.transaction() as db:
                    if not self.authorized(db,owner):
                        raise Denied()
                    job.preview.apply(root,head,project)
                    audit(db,user["name"],"cli.apply",project+"/"+job.id)
                with job.lock:
                    job.state = "applied"
                    job.revision += 1
                job.append("\nFiles taken over. Check changes in the git diff.")
            return job.result()
