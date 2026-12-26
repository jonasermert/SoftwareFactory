"""Phase 83 · Testing package changes against affected consumers."""
import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import subprocess
import tempfile
import yaml
from scripts.desktop_checkouts import git
from scripts.projects import project,package_root,verify_origin
from .common import require,choice,card,report,json_field,digest,allowed
from .p081 import catalog,links

TITLE = "Consumer sample"


@contextmanager
def local_copy(root,head):
    require(root.is_dir() and git(root,"rev-parse","HEAD")==head)
    with tempfile.TemporaryDirectory(prefix="factory-check-") as tmp:
        target=Path(tmp)/"source"
        for args in (["clone","--local","--no-hardlinks","--no-checkout","--",str(root),str(target)],
                     ["-C",str(target),"checkout","--detach",head]):
            subprocess.run(["git","-c","core.hooksPath="+str(Path(tmp)/"hooks"),*args],
                           stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True,timeout=90)
        require(git(target,"rev-parse","HEAD")==head)
        yield target


def verdict(a,b):
    if "missing" in (a,b):
        return "Open"
    return {("passed","failed"):"Regression",("passed","passed"):"Stable",
            ("failed","passed"):"Fixed",("failed","failed"):"Baseline already failed"}[a,b]


def fingerprints(root):
    import hashlib
    return {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in
            (root/"pubspec.yaml",root/"pubspec.lock",root/"pubspec_overrides.yaml") if p.is_file() and not p.is_symlink()}


def trial(plan,roots,tool,runner=subprocess.run):
    originals={k:package_root(roots[k],project(plan[k])) for k in ("consumer","provider")}
    hashes={k:fingerprints(path) for k,path in originals.items()}
    try:
        return execute(plan,roots,tool,runner)
    finally:
        require(hashes=={k:fingerprints(path) for k,path in originals.items()},"Original modified")


def execute(plan,roots,tool,runner=subprocess.run):
    for k in ("consumer","provider"):
        verify_origin(roots[k],project(plan[k])["repository"])
    output={}
    steps={}
    for mode in ("base","candidate"):
        with local_copy(roots["consumer"],plan["consumerHead"]) as app, local_copy(roots["provider"],plan["providerHead"]) as lib:
            source=package_root(app,project(plan["consumer"]))
            dependency=package_root(lib,project(plan["provider"]))
            if source.resolve()!=source or dependency.resolve()!=dependency:
                raise ValueError("linked package")
            if mode=="candidate":
                override=source/"pubspec_overrides.yaml"
                require(not override.exists() and not override.is_symlink())
                override.write_text(yaml.safe_dump({"dependency_overrides":{
                    project(plan["provider"])["name"]:{"path":str(dependency)}}}))
            selected=plan.get("widgetTests",[])
            require(isinstance(selected,list) and len(selected)<=50)
            for path in selected:
                require(isinstance(path,str) and path.startswith("test/") and path.endswith("_test.dart")
                        and not any(x in (".","..","") for x in path.split("/")) and chr(92) not in path
                        and (source/path).is_file() and (source/path).resolve()==source/path)
            output[mode]="passed"
            steps[mode]={}
            for args in (["pub","get","--offline"],["test",*selected]):
                try:
                    code=runner([tool,*args],cwd=source,timeout=600,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode
                except (FileNotFoundError,subprocess.TimeoutExpired):
                    output[mode]="missing"
                    steps[mode][args[0]]="missing"
                    break
                steps[mode][args[0]]="failed" if code else "passed"
                if code:
                    output[mode]="failed"
                    break
    return dict(plan=digest(plan),steps=steps,**output)


def panel(c):
    data=catalog(c)
    for edge in links(data):
        k=edge["consumer"]
        if edge["provider"]!=c.key or not edge["direct"] or k==c.key:
            continue
        plan=dict(consumer=k,provider=c.key,consumerHead=data[k]["commit"],providerHead=data[c.key]["commit"])
        key=digest(plan)
        if c.op=="result" and c.ref==key:
            row=json_field(c)
            require(row["plan"]==key and all(row[m] in ("passed","failed","missing") for m in ("base","candidate")))
            c.save("consumerSteps",key,row.get("steps",{}))
            c.save("consumer",key,dict(base=row["base"],candidate=row["candidate"]))
        row=c.get("consumer",key)
        yield report(k,plan,str(c.get("consumerSteps",key,{})),plan["consumerHead"],plan["providerHead"],"Isolated path override · pub get --offline · test",
                     verdict(row["base"],row["candidate"]) if row else "Open",
                     actions=[choice("Assignment of report","result",key,**{"Enter JSON":"Plan, base and candidate"})] if c.operator else [])


def example(t):
    with tempfile.TemporaryDirectory() as tmp:
        path=Path(tmp)
        (path/"pubspec.yaml").write_text("name: sample")
        before=fingerprints(path)
        (path/"pubspec.lock").write_text("changed")
        t.assertNotEqual(before,fingerprints(path))
    t.assertEqual(verdict("passed","failed"),"Regression")
    t.assertEqual(verdict("failed","failed"),"Baseline already failed")
    t.assertEqual(verdict("missing","failed"),"Open")


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("plan",type=Path)
    p.add_argument("consumer",type=Path)
    p.add_argument("provider",type=Path)
    p.add_argument("--trusted",action="store_true",required=True)
    a=p.parse_args()
    plan=json.loads(a.plan.read_text())
    tool="flutter" if project(plan["consumer"])["type"].startswith("flutter") else "dart"
    print(json.dumps(trial(plan,dict(consumer=a.consumer.resolve(),provider=a.provider.resolve()),tool)))
