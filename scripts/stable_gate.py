"""Evaluate a named release candidate without publishing."""
import argparse
import json
from pathlib import Path
import time
from scripts.ops_core import require,card,button
from scripts.stability import sha,name
from scripts.work_orders import digest

CANDIDATE="c651833cbee97e72416f2fb2eb86e1860306fc33"
DUTIES={"Browser":(74,"Check three browsers on the candidate"),"macOS":(93,"On macOS Install and start"),
        "Windows":(77,"Setup, restart and test on fresh account"),
        "Raspberry Pi":(77,"Check ARM64 on real hardware"),"Docker":(77,"AMD64-Container ersetzen"),
        "Warp":(92,"Detecting the approved run"),"Pilot":(92,"Independent reviews and regressions"),
        "Artifacts":(91,"Parts list and SHA-256 check"),"Rollback":(76,"Testing for restoration on candidates")}


def matrix(commit,checks,now):
    sha(commit)
    result=[]
    for key,(issue,next_step) in DUTIES.items():
        check=checks.get(key,{})
        if not check or not check.get("reference"):
            why="Detection missing"
        elif check.get("commit")!=commit:
            why="Other Commit"
        elif check.get("mode")!="real":
            why="Simulation or unknown origin"
        elif not 0<=now-check.get("at",0)<7*86400:
            why="Proof of obsolete"
        elif check.get("status")!="passed":
            why="Not applicable"
        else:
            why=""
        result.append(dict(key=key,reason=why,issue=issue,next=next_step,reference=name(check["reference"]) if check.get("reference") else "–"))
    return result


def report(commit,checks):
    rows=matrix(commit,checks,time.time())
    return dict(commit=commit,checks=checks,open=[row for row in rows if row["reason"]],matrix=rows)


def panel(c):
    c.access(admin=True)
    require(c.key=="softwarefactory","Select the softwarefactory project.")
    checks=c.get("stable","checks",{})
    if c.op=="import":
        raw=json.loads(c.fields["Evidence of JSON"])
        require(raw["commit"]==CANDIDATE)
        checks={k:{field:v[field] for field in ("commit","mode","at","status","reference")}
                for k,v in raw["checks"].items() if k in DUTIES}
        for v in checks.values():
            sha(v["commit"])
            require(type(v["at"]) is int and v["mode"] in ("real","simulated") and v["status"] in ("passed","failed"))
        c.save("stable","checks",checks)
    result=report(CANDIDATE,checks)
    binding=digest(result)
    if c.op=="decide":
        outcome=c.fields["Decision"]
        require(binding==c.ref and (outcome=="Delays" or outcome=="Approve" and not result["open"]))
        reason=c.fields["Reason"].strip()
        require(0<len(reason)<=500)
        c.save("stableDecision",binding,dict(actor=c.user["name"],time=int(time.time()),commit=CANDIDATE,
               outcome=outcome,reason=reason))
    require(c.op in ("","import","decide"))
    record=c.get("stableDecision",binding)
    yield card("2.0.0-rc.10 · "+("Deferred" if result["open"] else "Manual decision needed"),
               CANDIDATE, "Admin information · No automatic verification of origin",
               json.dumps(record,ensure_ascii=False) if record else "No personal decision",
               export=json.dumps(dict(result,decision=record),indent=2),
               actions=[button("Matrix einlesen","import",fields={"Evidence of JSON":"commit, checks"}),
               button("Documenting the decision","decide",binding,{"Decision":["Delays"]+
                      ([] if result["open"] else ["Approve"]),"Reason":""})])
    for row in result["matrix"]:
        yield card(row["key"],row["reason"] or "Passed",row["reference"],row["next"])


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("file",type=Path,nargs="?")
    args=parser.parse_args()
    data=json.loads(args.file.read_text()) if args.file else dict(commit=CANDIDATE,checks={})
    if data["commit"]!=CANDIDATE:
        parser.error("Other candidate")
    result=report(CANDIDATE,data["checks"])
    print(json.dumps(result,indent=2))
    raise SystemExit(2 if result["open"] else 0)
