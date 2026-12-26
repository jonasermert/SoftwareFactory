"""Keep local results and required hosted or native evidence separate."""
import argparse
import json
from pathlib import Path
from scripts import acceptance_report as web, platform_report, ci_health
from scripts.ops_core import require,card
from scripts.stability import sha

JOBS={**{f"browser ({k})":("browser","unknown",k) for k in web.BROWSERS},
      **{f"container ({k})":("docker",k,"container") for k in web.ARCHS},
      "portable":("windows","amd64","portable")}


def collect(c):
    for run in ci_health.observations(c):
        url=f"https://github.com/{c.store.projects[c.key]['repository']}/actions/runs/{run['id']}/attempts/{run['attempt']}"
        for j in run["jobs"]:
            if j["job"] in JOBS:
                yield [run["commit"],*JOBS[j["job"]],"github",j["state"],url]
    if c.key!="softwarefactory":
        return
    for target in ("desktop","web"):
        path=c.store.state/(target+"-acceptance.json")
        if path.is_file() and not path.is_symlink() and path.stat().st_size<=web.MAX_SIZE:
            report=web.validate(json.loads(path.read_text(encoding="utf-8")))
            if report["commit"]:
                for k,v in report["checks"].items():
                    platform,arch,kind=("browser","unknown",k) if k in web.BROWSERS else (
                        ("docker",k,"container") if k in web.ARCHS else ("local","unknown",k))
                    yield [report["commit"],platform,arch,kind,"local",v["status"],path.name]
    for r in platform_report.overview(c.store.state,None)["results"]:
        target,arch=r["target"].split("-")
        yield [r["commit"],target,arch,"acceptance",r["mode"],"passed" if r["passed"] else "failed",
               r["target"]+" · "+r["createdAt"]]


def matrix(commit,rows):
    sha(commit)
    selected=[r for r in rows if r[0]==commit]
    required=[(*v,"github") for v in JOBS.values()]+[("pi","arm64","acceptance","hardware")]
    pending=[]
    for req in required:
        matches=[r[5] for r in selected if tuple(r[1:5])==req]
        if not matches or set(matches)!={"passed"}:
            pending.append(" · ".join(req))
    return dict(commit=commit,rows=selected,open=pending)


def panel(c):
    require(not c.op)
    rows=list(collect(c))
    for head in dict.fromkeys(r[0] for r in rows):
        result=matrix(head,rows)
        yield card(head,*["Open · "+v for v in result["open"]],export=json.dumps(result,indent=2))
        for row in result["rows"]:
            yield card(" · ".join(row[1:6]),head,row[6],url=row[6] if row[4]=="github" else None)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("file",type=Path)
    data=json.loads(parser.parse_args().file.read_text())
    print(json.dumps(matrix(data["commit"],data["rows"]),indent=2))
