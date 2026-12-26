"""Phase 96 · Adding new projects to the factory with a guided sample."""
import argparse,json,os,tempfile,yaml,re
from pathlib import Path
from scripts.projects import verify_origin,git,registry,inspect,ROOT
from .common import checkout,tree,manifest,choice,card,report,digest,require,members
from .p083 import local_copy

TITLE = "Project onboarding"


def profile(spec,files,path):
    prefix=path.removesuffix("pubspec.yaml")
    deps=spec.get("dependencies") or {}
    sdk=(spec.get("environment") or {}).get("sdk")
    require(spec.get("name") and sdk)
    return dict(name=spec["name"],sdk=sdk,dependencies=sorted(deps),
                kind="Flutter app" if "flutter" in deps and prefix+"lib/main.dart" in files else
                "Flutter package" if "flutter" in deps else "Dart app" if prefix+"lib/main.dart" in files or (spec.get("publish_to")=="none" and any(k.startswith(prefix+"bin/") and k.endswith(".dart") for k in files)) else "Dart package",
                tests=sorted(k for k in files if k.startswith((prefix+"test/",prefix+"integration_test/")) and k.endswith("_test.dart")))


def scan(root,head):
    index=tree(root,head)
    return {p:profile(manifest(root,index,p),index,p) for p in index if p=="pubspec.yaml" or p.endswith("/pubspec.yaml")}


def proposal(repository,key,profiles,path,scope):
    require(path in profiles and re.fullmatch(r"[a-z0-9][a-z0-9-]*",key) and scope.strip())
    require(re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[a-zA-Z0-9_.-]+",repository))
    item=profiles[path]
    result=dict(repository=repository,name=item["name"],type=item["kind"].lower().replace(" ","-").replace("paket","package"),scope=scope)
    if path!="pubspec.yaml":
        result["directory"]=path.removesuffix("/pubspec.yaml")
    return result


def register(config,key,item,head,confirmation=None):
    before=config.read_bytes()
    existing=registry(config)
    require(not config.is_symlink() and key not in existing,"Project already registered")
    text=(before if existing else b"")+b"\n"+yaml.safe_dump({key:item},allow_unicode=True,sort_keys=False).encode()
    token=digest([before.hex(),item,key,head])
    with tempfile.TemporaryDirectory(dir=config.parent) as tmp:
        target=Path(tmp)/config.name
        target.write_bytes(text)
        require(registry(target)=={**existing,key:item})
        if confirmation:
            require(token==confirmation and before==config.read_bytes(),"Preview no longer current")
            target.chmod(config.stat().st_mode & 0o777)
            os.replace(target,config)
    return dict(add={key:item},head=head,confirmation=token,applied=bool(confirmation))


def panel(c):
    root,head=checkout(c)
    if not root:
        yield card("Assign Verified Working Copy First")
        return
    if not c.op:
        yield card("Checking package folders",head,actions=[choice("Search for packages","scan")] if c.admin else [])
        return
    c.access(admin=True)
    found=scan(root,head)
    if not found:
        yield card("No package found")
    people=sorted(members(c))
    for path,info in found.items():
        yield report(path,info,info["kind"],info["sdk"],str(info["dependencies"]),str(info["tests"]),
            actions=[choice("Simulated task","plan",fixed={"Path":path},Person=people,Environment=["Windows","Linux","macOS"])])
    if c.op in ("plan","confirm"):
        path=c.fields["Path"]
        require(path in found and c.fields["Person"] in people and c.fields["Environment"] in ("Windows","Linux","macOS"))
        plan=dict(commit=head,package=found[path],settings=c.fields)
        before=c.get("onboarding",path)
        token=digest([before,plan])
        if c.op=="confirm":
            require(c.ref==token)
            c.save("onboarding",path,plan)
            yield card("Test profile stored",path)
        else:
            yield report("Preview",dict(before=before,after=plan),str(before),"→ "+str(plan),
                         "No test found" if not found[path]["tests"] else "Test targets available",
                         actions=[choice("Applying the test profile","confirm",token,c.fields)])


def example(t):
    from scripts.access import Denied
    with tempfile.TemporaryDirectory() as tmp:
        config=Path(tmp)/"projects.yaml"
        config.write_text("{}")
        item=proposal("sample_apps/Sample","sample",{"a/pubspec.yaml":dict(name="app",kind="Flutter app")},"a/pubspec.yaml","Probe")
        plan=register(config,"sample",item,"head")
        t.assertEqual(config.read_text(),"{}")
        t.assertRaises(Denied,register,config,"sample",item,"new",plan["confirmation"])
        register(config,"sample",item,"head",plan["confirmation"])
        t.assertRaises(Denied,register,config,"sample",item,"head")
    spec=dict(name="a",environment=dict(sdk="^3.0.0"))
    t.assertEqual(profile(spec,[],"pubspec.yaml")["kind"],"Dart package")
    spec["dependencies"]={"flutter":{}}
    t.assertEqual(profile(spec,["a/lib/main.dart"],"a/pubspec.yaml")["kind"],"Flutter app")


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("root",type=Path)
    p.add_argument("repository")
    p.add_argument("--key")
    p.add_argument("--scope")
    p.add_argument("--manifest")
    p.add_argument("--confirm",help="Checksum of the previously displayed preview")
    p.add_argument("--trusted-test",action="store_true",help="Start tests only in trusted local copy")
    args=p.parse_args()
    verify_origin(args.root,args.repository)
    head=git(args.root,"rev-parse","HEAD")
    with local_copy(args.root,head) as copy:
        profiles=scan(copy,head)
        require(profiles and profiles==scan(args.root,head))
        if not args.key:
            require(not args.confirm and not args.trusted_test)
            print(json.dumps(profiles,indent=2))
        else:
            path=args.manifest or (next(iter(profiles)) if len(profiles)==1 else None)
            item=proposal(args.repository,args.key,profiles,path,args.scope or "")
            check=inspect(copy,item)
            if args.trusted_test:
                import subprocess
                from scripts.projects import package_root
                tool="flutter" if item["type"].startswith("flutter") else "dart"
                for cmd in (["pub","get","--offline"],["test"]):
                    subprocess.run([tool,*cmd],cwd=package_root(copy,item),check=True,timeout=900)
            verify_origin(args.root,args.repository)
            require(head==git(args.root,"rev-parse","HEAD"))
            plan=register(ROOT/"config/projects.yaml",args.key,item,head,args.confirm)
            print(json.dumps(dict(plan=plan,check=check),indent=2))
