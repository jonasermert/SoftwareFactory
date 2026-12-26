"""Read bounded project-local template manifests. Never load code from a template."""
from importlib import import_module
from importlib.util import find_spec
from itertools import islice
import json
import re

from scripts.access import Denied
from .common import card, digest, report, require

PLATFORMS = {"android","ios","web","macos","windows","linux"}


def regular(path):
    return not path.is_symlink() and not getattr(path,"is_junction",lambda: False)()


def component(value):
    return (isinstance(value,str) and re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,80}",value)
            and not value.endswith(".") and not re.fullmatch(r"(?i)(con|prn|aux|nul|com\d|lpt\d)(\..*)?",value))


def parse(raw):
    obj = json.loads(raw)
    require(type(obj) is dict and set(obj)=={"name","version","source","license","platforms","features","files"})
    for key in ("name","version","source","license"):
        s=obj[key]
        require(isinstance(s,str) and s.isprintable() and s.strip() and len(s)<=200)
    require(re.fullmatch(r"\d+\.\d+\.\d+(?:-[a-zA-Z0-9.-]+)?",obj["version"]))
    for key in ("platforms","features"):
        values=obj[key]
        require(type(values) is list and len(values)<=32 and all(component(x) for x in values)
                and len(set(values))==len(values))
    require(obj["platforms"] and set(obj["platforms"])<=PLATFORMS)
    files=obj["files"]
    require(type(files) is dict and 1<=len(files)<=128)
    require(len({name.casefold() for name in files})==len(files))
    for name,value in files.items():
        parts=name.split("/")
        require(len(parts)<=12 and all(component(x) for x in parts) and isinstance(value,str))
        require(not any(name.casefold().startswith(other.casefold()+"/") for other in files))
    return obj


def catalog(state,project):
    require(component(project))
    parent=state/"templates"
    root=parent/project
    found={}
    skipped=0
    if not regular(parent) or not regular(root) or not root.is_dir():
        return found,0
    entries=list(islice(root.iterdir(),65))
    require(len(entries)<=64,"Maximal 64 Templates per project.")
    for folder in sorted(entries):
        try:
            path=folder/"template.json"
            if not regular(folder) or not folder.is_dir() or not regular(path) or not path.is_file():
                skipped+=1
                continue
            require(path.stat().st_nlink==1 and path.stat().st_size<=131072)
            with path.open("rb") as stream:
                raw=stream.read(131073)
            require(len(raw)<=131072)
            obj=parse(raw.decode("utf-8"))
            found[digest(obj)]=obj
        except (OSError,ValueError,TypeError,Denied,RecursionError):
            skipped+=1
    return found,skipped


def panel(c):
    if c.op:
        c.access()
    templates,skipped=catalog(c.store.state,c.key)
    if c.op:
        require(c.ref in templates,"Submission modified. Please reload.")
    yield card("Local project templates",f"{len(templates)} Templates · {skipped} invalid or linked",
               f"Profile folders · templates/{c.key}/<version>/template.json")
    for ref,item in templates.items():
        meta={k:v for k,v in item.items() if k!="files"}
        yield report(item["name"]+" · "+item["version"],dict(meta,sha256=ref),
                     item["source"],item["license"],", ".join(item["platforms"]),
                     f"{len(item['files'])} Files · {ref[:12]}")
        for module in ("starter_options","starter_ids","starter_build","starter_diff"):
            path=f"scripts.extensions.{module}"
            if find_spec(path):
                yield from import_module(path).panel(c,ref,item)
