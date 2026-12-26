"""Preview native CLI generators outside the working copy. Add new Dart files only."""
import hashlib
import os
from pathlib import Path
import re
import tempfile

from scripts.access import Denied

KINDS = ("model","provider","feature","module")


def require(ok, message="Generator or name invalid. Example · cli generate model user_profile"):
    if not ok:
        raise Denied(400,message)


def enabled(project):
    return bool(project and project in os.getenv("FACTORY_CLI_WRITE","").split(","))


def commands(project):
    names = ("user_profile","session","login","order_history")
    for kind,name in zip(KINDS,names):
        yield f"generate {kind} {name} --dry-run"
        if enabled(project):
            yield f"generate {kind} {name}"


def prepare(args,project):
    require(len(args) in (3,4) and args[1] in KINDS and
            re.fullmatch(r"[a-z][a-z0-9]*(?:_[a-z0-9]+)*",args[2]) and len(args[2])<=50)
    if len(args)==4:
        require(args[3]=="--dry-run")
        return args,None
    require(enabled(project),"Write access for this project is disabled on the host.")
    return args,Preview()


def path_for(root,relative):
    require(re.fullmatch(r"(?:lib|test)/(?:[a-zA-Z0-9_]+/)*[a-zA-Z0-9_]+\.dart",relative),
            "Only new dart files allowed under lib or test.")
    dest=root/relative
    for part in dest.relative_to(root).parts:
        require(not re.fullmatch(r"(?:con|prn|aux|nul|com\d|lpt\d)(?:\.dart)?",part,re.I))
    require(dest.resolve()==dest and not dest.is_symlink() and not dest.exists(),
            "File existing or linked · "+relative)
    return dest


def fingerprint(root):
    digest=hashlib.sha256()
    # The project CLI may keep its own settings next to the manifest.
    settings=sorted(path.name for path in root.iterdir() if re.fullmatch(r"\.[a-z0-9_-]+\.yaml",path.name))
    for name in ("pubspec.yaml","pubspec.lock",*settings):
        path=root/name
        require(not path.is_symlink(),"Linked configuration.")
        if path.is_file():
            require(path.stat().st_size<=4_000_000)
            digest.update(name.encode())
            digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.digest()


class Preview:
    def __init__(self):
        self.temp=None
        self.files={}

    def stage(self,root,head):
        self.root,self.head,self.stamp=root,head,fingerprint(root)
        self.temp=tempfile.TemporaryDirectory(prefix="factory-cli-")
        self.folder=Path(self.temp.name).resolve()
        (self.folder/"pubspec.yaml").write_bytes((root/"pubspec.yaml").read_bytes())
        return self.folder

    def cleanup(self):
        if self.temp:
            self.temp.cleanup()

    def collect(self):
        summary=["","Preview · No changes in the checkout yet"]
        size=0
        for path in sorted(self.folder.rglob("*")):
            require(not path.is_symlink(),"Linked output.")
            if path.is_dir() or path==self.folder/"pubspec.yaml":
                continue
            name=path.relative_to(self.folder).as_posix()
            path_for(self.root,name)
            require(path.is_file() and len(self.files)<32)
            size+=path.stat().st_size
            require(size<=24000,"Preview too big.")
            data=path.read_bytes()
            summary.extend(["+ "+name,data.decode("utf-8")])
            self.files[name]=data
        require(self.files,"No new Dart files.")
        return "\n".join(summary)

    def apply(self,root,head,project):
        require(enabled(project) and self.files and root==self.root and head==self.head and
                self.stamp==fingerprint(root),"Working copy or release modified. Renew the preview.")
        for name in self.files:
            path_for(root,name)
        written=[]
        folders=[]
        try:
            for name,data in self.files.items():
                dest=path_for(root,name)
                parent=root
                for part in dest.relative_to(root).parts[:-1]:
                    parent=parent/part
                    if not parent.exists():
                        parent.mkdir()
                        folders.append(parent)
                path_for(root,name)
                with dest.open("xb") as file:
                    written.append((dest,os.fstat(file.fileno()).st_ino))
                    file.write(data)
        except (OSError,Denied) as exc:
            for path,inode in reversed(written):
                try:
                    if path.resolve()==path and path.lstat().st_ino==inode:
                        path.unlink()
                except OSError:
                    pass
            for folder in reversed(folders):
                try:
                    folder.rmdir()
                except OSError:
                    pass
            raise Denied(400,"Takeovers terminated. Check checkout.") from exc
        self.files.clear()
