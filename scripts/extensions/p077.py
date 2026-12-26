"""Phase 77 · Running Flutter Integration Tests as a Device Matrix."""
import argparse
import json
import re
import subprocess
from pathlib import Path
from uuid import uuid4
from scripts.desktop_checkouts import git
from .common import checkout,tree,card,choice,require,now,report,digest
from .p076 import ready, screen_name

TITLE = "Device matrix"


def match(row,devices):
    return [d for d in devices if "integration" in d["tests"] and screen_name(row["screen"]) == screen_name(d["screen"])
            and all(row[x]==d[x] for x in ("system","kind"))]


def validate(rows):
    require(isinstance(rows,list) and 1<=len(rows)<=30)
    for target in rows:
        if isinstance(target, dict) and "screen" in target:
            target["screen"] = screen_name(target["screen"])
    require(all(type(v) is dict and set(v)=={"kind","system","screen"} and
                v["screen"] in ("compact","medium","wide") and v["kind"] in
                ("Android","Android-Emulator","iOS","iOS-Simulator") and
                re.fullmatch(r"[0-9.]{1,14}",v["system"]) for v in rows))
    require(len({digest(v) for v in rows})==len(rows),"Double combination")


def panel(c):
    root,head=checkout(c)
    if not root:
        yield card("Working copy missing")
        return
    folder=c.store.projects[c.key].get("directory",".").strip("./")
    prefix=(folder+"/" if folder else "")+"integration_test/"
    paths=[k for k in tree(root,head) if k.startswith(prefix) and k.endswith("_test.dart")]
    if c.operator and paths:
        yield card("Define matrix",actions=[choice("Preview","plan",Test=paths,**{"Objectives JSON":'[{"kind":"Android","system":"15","screen":"compact"}]'})])
    if c.op in ("plan","confirm"):
        rows=json.loads(c.fields["Objectives JSON"])
        require(c.fields["Test"] in paths and 1<=len(rows)<=30)
        validate(rows)
        if c.op=="plan":
            yield report("Preview",rows,*[str(v)+" · "+str(sum(ready(d,c.get("machine",d["node"]),now()) for d in match(v,c.all("device"))))+" Available" for v in rows],
                         actions=[choice("Storage of the matrix","confirm",head,c.fields)])
            return
        require(c.ref==head)
        require(not any(j["state"]=="pending" and j["commit"]==head for j in c.all("deviceJob")),"Ending open runs first")
        c.save("matrix",head,dict(test=c.fields["Test"],rows=rows))
    plan=c.get("matrix",head)
    if not plan:
        yield card("No current matrix",head,*paths)
        return
    devices=[d for d in c.all("device") if ready(d,c.get("machine",d["node"]),now())]
    passed=0
    for target in plan["rows"]:
        key=digest([head,plan["test"],target])
        choices=match(target,devices)
        eligible=[d["id"] for d in choices if d.get("owner")==c.user["name"]]
        job=c.get("deviceJob",key)
        if c.ref==key and c.op=="request":
            require(c.fields["Device"] in eligible and (not job or job["state"] in ("failed","cancelled")))
            require(not any(j["state"]=="pending" and j["commit"]==head and j["device"]==c.fields["Device"] for j in c.all("deviceJob")),"Equipment under control")
            job=dict(owner=c.user["name"],commit=head,id=uuid4().hex,device=c.fields["Device"],test=plan["test"],state="pending")
            c.save("deviceJob",key,job)
        if c.ref==key and c.op=="cancel":
            require(job and job["state"]=="pending" and (c.admin or job.get("owner")==c.user["name"]))
            job["state"]="cancelled"
            c.save("deviceJob",key,job)
            c.save("deviceHistory",job["id"],job)
        if c.ref==key and c.op=="result":
            result=json.loads(c.fields["Result JSON"])
            require(job and job["state"]=="pending" and job["device"] in eligible and job.get("owner")==c.user["name"] and
                    all(result[k]==job[k] for k in ("commit","id","device","test")))
            require(result["state"] in ("passed","failed","cancelled"))
            job.update(state=result["state"])
            c.save("deviceJob",key,job)
            c.save("deviceHistory",job["id"],job)
        buttons=[]
        if job and job["state"]=="passed":
            passed+=1
        elif job and job["state"]=="pending":
            if c.admin or job.get("owner")==c.user["name"]:
                buttons.append(choice("Documentation of the termination","cancel",key))
                if job["device"] in eligible:
                    buttons.append(choice("Accepting the result","result",key,**{"Result JSON":"Run report"}))
        elif eligible and c.operator:
            buttons.append(choice("Request for combination","request",key,Device=eligible))
        yield report(str(target),job or target,plan["test"],job["id"]+" · "+job["state"] if job else "Open",
                     job["state"] if job else None,"Device missing or not reserved" if not eligible else None,actions=buttons)
    yield card(f"{passed} of {len(plan['rows'])} passed",head)


def example(t):
    row=dict(kind="Android",system="15",screen="medium")
    from scripts.access import Denied
    validate([row])
    t.assertRaises(Denied,validate,[row,row])
    device=dict(row,tests=["integration"])
    t.assertEqual(match(row,[device]),[device])
    t.assertEqual(match(dict(row,screen="wide"),[device]),[])


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("request",type=Path)
    p.add_argument("root",type=Path)
    p.add_argument("--approved-isolated-test-device",required=True)
    args=p.parse_args()
    item=json.loads(args.request.read_text())
    root=args.root.resolve()
    test=item["test"]
    require(re.fullmatch(r"(?:[\w-]+/)*integration_test/[\w/-]+_test\.dart",test))
    require(git(root,"rev-parse","HEAD")==item["commit"] and not git(root,"status","--porcelain"))
    require(re.fullmatch("[a-zA-Z0-9._:-]+",args.approved_isolated_test_device))
    base=root/test.split("integration_test/")[0]
    require((root/test).resolve().is_relative_to(root) and base.resolve().is_relative_to(root))
    try:
        code=subprocess.call(["flutter","test","integration_test/"+test.split("integration_test/",1)[1],
                              "-d",args.approved_isolated_test_device],cwd=base,stdout=__import__("sys").stderr,timeout=1800)
        item["state"]="passed" if code==0 else "failed"
    except (KeyboardInterrupt,subprocess.TimeoutExpired):
        item["state"]="cancelled"
    print(json.dumps({k:item[k] for k in ("commit","id","device","test","state")}))
