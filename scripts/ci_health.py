"""Read one selected actions attempt. No logs, retries or mutations."""
import json
import re
from scripts.github_api import Problem
from scripts.github_view import github_client
from scripts.ops_core import require,button,card
from scripts.policy import ROOT
from scripts.stability import sha


def clean(text):
    if not text or re.search(r"[/\\@]|token|secret|password|bearer|[A-Za-z0-9_-]{32,}",str(text),re.I):
        return "–"
    return str(text).replace("\n"," ")[:180]


def classify(job):
    steps=[s for s in job.get("steps",[]) if s.get("started_at") and s.get("conclusion")!="skipped"]
    code=job.get("conclusion")
    if code in ("cancelled","skipped","neutral","stale"):
        status=code
    elif job.get("status")!="completed":
        status="running" if job.get("status")=="in_progress" else "queued"
    elif not steps:
        status="before-steps" if code in ("failure","timed_out","startup_failure") else "unknown"
    elif code=="success":
        status="passed"
    elif any(s.get("conclusion")=="failure" for s in steps):
        status="step-failed"
    else:
        status="interrupted"
    return dict(job=clean(job["name"]),state=status,first=clean(steps[0]["name"]) if steps else "–",
                message=clean(job.get("message")))


def fetch(client,repository,number):
    prefix=f"repos/{repository}/actions/runs/{number}"
    run=client.api(prefix)
    require(run["id"]==number and run["repository"]["full_name"]==repository)
    attempt=int(run["run_attempt"])
    response=client.api(f"{prefix}/attempts/{attempt}/jobs?per_page=100")
    jobs=response["jobs"]
    for job in jobs:
        require(job["head_sha"]==run["head_sha"] and job["run_id"]==number)
        if job.get("conclusion")=="failure" and job.get("check_run_url"):
            check=job["check_run_url"].split("/")[-1]
            if check.isdecimal():
                try:
                    notes=client.api(f"repos/{repository}/check-runs/{check}/annotations?per_page=1")
                    if notes:
                        job["message"]=notes[0].get("message")
                except Problem:
                    pass
    return dict(id=number,workflow=clean(run["name"]),attempt=attempt,commit=sha(run["head_sha"]),
                jobs=[classify(j) for j in jobs],partial=response["total_count"]>len(jobs))


def prefetch(store,user,data):
    mode=data.get("page")
    if mode not in ("ci_health","pr_quality","merge_view") or data.get("op")!="read":
        return None
    key=data.get("project")
    require(user["role"]=="admin" and isinstance(key,str) and key in store.projects)
    require(isinstance(data.get("fields"),dict))
    number=data.get("ref") if mode=="pr_quality" else data["fields"].get("PR" if mode=="merge_view" else "Run ID")
    require(isinstance(number,str) and re.fullmatch("[1-9][0-9]{0,16}",number))
    try:
        if store.overview.desktop:
            client=store.overview.catalog.client()
        else:
            require(key in store.github.targets,"GitHub Read Access Not Enabled for the Project.")
            client=github_client()
        repo=store.projects[key]["repository"]
        if mode=="merge_view":
            from scripts.extensions.lab.live import read
            return read(client,repo,int(number))
        if mode=="pr_quality":
            pr=client.api(f"repos/{repo}/pulls/{number}")
            require(pr["number"]==int(number) and pr["base"]["repo"]["full_name"]==repo)
            return dict(base=sha(pr["base"]["sha"]),head=sha(pr["head"]["sha"]))
        return fetch(client,repo,int(number))
    except (Problem,KeyError,ValueError,TypeError,OSError):
        return {"error":"Checking reading rights or running · No assessment possible."}


def observations(c):
    records=c.all("ci")
    if c.key=="softwarefactory":
        for v in json.loads((ROOT/"campaigns/ci-observation.json").read_text()):
            if not any(r["id"]==v["id"] for r in records):
                records.append(dict(v,jobs=[classify(job) for job in v["jobs"]]))
    return records


def panel(c):
    require(c.op in ("","read"))
    if c.op:
        c.access(admin=True)
        require(c.incoming and not c.incoming.get("error"),"Checking the run or reading rights. Cause unknown.")
        r=c.incoming
        c.save("ci",f"{r['id']}-{r['attempt']}",r)
    if c.admin:
        yield card("Read GitHub Actions","Only the last attempt of the selected run, maximum 100 Jobs.",
                   actions=[button("Getting the run","read",fields={"Run ID":"50503210807"})])
    for r in observations(c):
        url=f"https://github.com/{c.store.projects[c.key]['repository']}/actions/runs/{r['id']}/attempts/{r['attempt']}"
        yield card(f"{r['workflow']} · {r['id']} · Test {r['attempt']}",r["commit"],
                   "Incomplete Job List" if r.get("partial") else None,
                   *[j["job"]+" · "+("First step failed" if j["state"]=="before-steps" else j["state"])+
                     " · First step "+j["first"]+" · "+(j["message"] if j["message"]!="–" else "No diagnosis")
                     for j in r["jobs"]],url=url,export=json.dumps(r,indent=2))
