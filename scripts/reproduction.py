import argparse
import json
from pathlib import Path
from scripts import runtime_profile
from scripts.ops_core import require,check,CHECKS,card,button
from scripts.work_orders import digest
from scripts.stability import sha
from scripts.access import Denied
from scripts.github_api import Problem
from scripts.desktop_checkouts import git


def package(job,step):
    require(step in CHECKS and job["results"][step]["ok"] is False)
    body=dict(schema="factory.reproduction.v1",run=job["id"],task=job["task"],version=job["version"],
              order=job["sha"],commit=job["head"],profile=job["profile"],step=step,error="git-"+step)
    return dict(body,checksum=digest(body))


def validate(data):
    require(data["schema"]=="factory.reproduction.v1" and data["step"] in CHECKS)
    sha(data["commit"])
    for item,field in [(data,"checksum"),(data["profile"],"sha256")]:
        require(item[field]==digest({k:v for k,v in item.items() if k!=field}),"Checksum invalid.")


def repeat(data,root,step=None,corrected=False):
    validate(data)
    local=runtime_profile.capture(root)
    head=git(root,"rev-parse","--verify","HEAD^{commit}")
    require(local["tools"].get("git") and (corrected or head==data["commit"]),"Git or suitable commit missing.")
    result=dict(origin=data["checksum"],commit=head,profile=local["sha256"],
                environment="same" if local==data["profile"] else "different",state="preview")
    if step is not None:
        require(step==data["step"] and step in CHECKS)
        try:
            ok=check(root,head,step)
        except Problem:
            ok=False
        result.update(state="passed" if ok else "failed",error=None if ok else "git-"+step)
    return result


def panel(c):
    require(c.op in ("","compare"))
    found=False
    for job in c.all("run"):
        if job["state"]!="failed" or not job.get("profile"):
            continue
        for step,result in job["results"].items():
            if result["ok"] or step not in CHECKS:
                continue
            data=package(job,step)
            lines=[data["commit"],data["error"]]
            if c.op and c.ref==data["checksum"]:
                trial=json.loads(c.fields["Result JSON"])
                require(trial["origin"]==c.ref and trial["state"] in ("failed","passed"))
                found=True
                lines.extend([sha(trial["commit"]),trial["state"],
                    "Misrecognition is the same as" if trial.get("error")==data["error"] else "Deviating from or corrected",
                    "Profile is the same" if trial["profile"]==data["profile"]["sha256"] else "Environment deviates"])
            yield card("Origin · "+job["id"],*lines,export=json.dumps(data,indent=2),
                       actions=[button("Compare repetition","compare",data["checksum"],{"Result JSON":""})])
    if c.op:
        require(found)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("file",type=Path)
    parser.add_argument("folder",type=Path)
    parser.add_argument("--run",choices=CHECKS)
    parser.add_argument("--corrected",action="store_true")
    args=parser.parse_args()
    try:
        require(args.file.stat().st_size<=65536)
        data=json.loads(args.file.read_text(encoding="utf-8"))
        print(json.dumps(repeat(data,args.folder.resolve(),args.run,args.corrected)))
    except (ValueError,TypeError,KeyError,Problem,Denied,OSError) as exc:
        parser.error(exc.reason if isinstance(exc,Denied) else "Check the package, git or checkout.")
