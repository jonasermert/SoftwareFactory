"""Phase 84 · Flutter and Dart SDK upgrades in a version matrix."""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import yaml
from pathlib import Path
from .common import choice,report,card,require,json_field,checkout
from .p083 import local_copy

TITLE = "SDK-Matrix"


def inspect(first,second):
    if not first or not second:
        return "SDK missing"
    for name in ("resolution","analysis","tests","build"):
        if first.get(name)!=second.get(name):
            return name
    return "Same level of staging" if first.get("lock")==second.get("lock") else "Lock file modified"


def version(tool):
    if not tool.is_file() or tool.stem not in ("dart","flutter"):
        return None
    response=subprocess.run([str(tool),"--version"],capture_output=True,text=True,timeout=60)
    match=re.search(r"(?:Flutter|Dart SDK version:)\s+(\d+\.\d+\.\d+)",response.stdout+response.stderr)
    return match[1] if match and not response.returncode else None


def dependencies(lock):
    if not lock.is_file() or lock.is_symlink():
        return {}
    packages=yaml.safe_load(lock.read_text(encoding="utf-8"))["packages"]
    return {name:str(v["version"]) for name,v in packages.items()}


def delta(a,b):
    return {k:[a.get(k),b.get(k)] for k in sorted(set(a)|set(b)) if a.get(k)!=b.get(k)}


def probe(tool,root,head,build,directory="."):
    if not tool.is_file() or tool.stem not in ("dart","flutter"):
        return None
    with local_copy(root,head) as copy,tempfile.TemporaryDirectory() as temp:
        require(not Path(directory).is_absolute() and ".." not in Path(directory).parts)
        package=copy/directory
        require(package.resolve()==package and package.is_relative_to(copy) and (package/"pubspec.yaml").is_file())
        copy=package
        cache=Path(temp)/"cache"
        source=Path(os.environ.get("PUB_CACHE",Path.home()/".pub-cache"))
        if source.is_dir():
            for kind in ("hosted","hosted-hashes"):
                if (source/kind).is_dir():
                    shutil.copytree(source/kind,cache/kind,symlinks=True)
        env=dict(os.environ,PUB_CACHE=str(cache),CI="true",DART_SUPPRESS_ANALYTICS="true")
        steps={"resolution":["pub","get","--offline"],"analysis":["analyze"],"tests":["test"]}
        if build and tool.stem=="flutter":
            steps["build"]=["build","web","--no-pub"]
        result={}
        for name,args in steps.items():
            code=subprocess.run([str(tool),*args],cwd=copy,env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=900).returncode
            result[name]="failed" if code else "passed"
            if code:
                break
        lock=copy/"pubspec.lock"
        result["lock"]=hashlib.sha256(lock.read_bytes()).hexdigest() if lock.is_file() and not lock.is_symlink() else None
        result["packages"]=dependencies(lock)
        return result


def matrix(tools,root,head,web,directory,parallel=False):
    if len(tools)!=2 or tools[0].stem!=tools[1].stem:
        raise ValueError("two matching SDK tools required")
    if parallel:
        from concurrent.futures import ThreadPoolExecutor
        paths=[tool.resolve(strict=True) for tool in tools]
        if paths[0].samefile(paths[1]) or paths[0].parent==paths[1].parent:
            raise ValueError("separate SDK installations required")
        with ThreadPoolExecutor(max_workers=2) as pool:
            jobs=[pool.submit(probe,t,root,head,web,directory) for t in tools]
            return [job.result() for job in jobs]
    return [probe(t,root,head,web,directory) for t in tools]


def panel(c):
    _,head=checkout(c)
    if not head:
        yield card("No project status")
        return
    if c.operator:
        yield card("SDK-Probe",head,actions=[choice("Read the Comparison","save",**{"Enter JSON":"Report of the local CLI"})])
    if c.op=="save":
        row=json_field(c)
        require(row["commit"]==head)
        for k in ("minimum","reference","candidate"):
            require(re.fullmatch(r"[0-9.]+",row[k]))
        for side in ("base","target"):
            item=row[side]
            if item is not None:
                packages=item.pop("packages",{})
                require(isinstance(packages,dict) and all(re.fullmatch(r"[a-zA-Z0-9_]+",k) and re.fullmatch(r"[a-zA-Z0-9.+-]+",v) for k,v in packages.items()))
                require(set(item)<={"resolution","analysis","tests","build","lock"})
                require(all(v in ("passed","failed") if k!="lock" else v is None or re.fullmatch("[a-f0-9]{64}",v) for k,v in item.items()))
                item["packages"]=packages
        require(min(tuple(map(int,row[k].split("."))) for k in ("reference","candidate"))>=tuple(map(int,row["minimum"].split("."))))
        c.save("sdk",head,{k:row[k] for k in ("commit","minimum","reference","candidate","base","target")})
    data=c.get("sdk",head)
    if data:
        changes=delta(*[(data[k] or {}).get("packages",{}) for k in ("base","target")])
        yield report(inspect(data["base"],data["target"]),data,"Package changes · "+str(changes),*[f"{k} · {v}" for k,v in data.items() if k not in ("base","target")],*[k+" · "+str({s:v for s,v in (data[k] or {}).items() if s!="packages"}) for k in ("base","target")])


def example(t):
    t.assertEqual(delta({"a":"1"},{"a":"2","b":"3"}),{"a":["1","2"],"b":[None,"3"]})
    t.assertIsNone(version(Path("missing-sdk")))
    t.assertEqual(inspect(None,{}),"SDK missing")
    t.assertEqual(inspect(dict(tests="failed"),dict(tests="passed")),"tests")


if __name__=="__main__":
    from scripts.desktop_checkouts import git
    p=argparse.ArgumentParser()
    p.add_argument("root",type=Path)
    p.add_argument("executables",type=Path,nargs=2)
    p.add_argument("--versions",nargs=3,required=True)
    p.add_argument("--directory",default=".")
    p.add_argument("--preflight",action="store_true")
    p.add_argument("--web",action="store_true")
    p.add_argument("--parallel",action="store_true",help="Check separate SDK installations in parallel")
    p.add_argument("--trusted",required=True,action="store_true")
    a=p.parse_args()
    minimum,ref,candidate=[tuple(map(int,v.split("."))) for v in a.versions]
    require(min(ref,candidate)>=minimum,"SDK under minimum version")
    root=a.root.resolve()
    head=git(root,"rev-parse","HEAD")
    executables=[t.absolute() for t in a.executables]
    require(executables[0].stem==executables[1].stem)
    actual=[version(tool) for tool in executables]
    if a.preflight or actual!=a.versions[1:]:
        print(json.dumps(dict(expected=a.versions[1:],installed=actual,ready=actual==a.versions[1:])))
        raise SystemExit(int(actual!=a.versions[1:]))
    results=matrix(executables,root,head,a.web,a.directory,a.parallel)
    print(json.dumps(dict(commit=head,minimum=a.versions[0],reference=a.versions[1],candidate=a.versions[2],
                          base=results[0],target=results[1])))
