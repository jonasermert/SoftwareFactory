"""Read GitHub state before the operations transaction. Never write to GitHub."""
from ..common import card, choice, now, report, require
from ...stability import sha


def read(client, repo, number):
    endpoint = f"repos/{repo}/pulls/{number}"
    def snapshot():
        p = client.api(endpoint)
        require(p["number"]==number and p["base"]["repo"]["full_name"]==repo)
        return dict(head=sha(p["head"]["sha"]),branch=p["base"]["ref"],base=sha(p["base"]["sha"]),
                    merged=p["merged"],draft=p["draft"],state=p["state"])
    before = snapshot()
    checks = client.api(f"repos/{repo}/commits/{before['head']}/check-runs?per_page=100")
    runs = checks["check_runs"]
    observed = {}
    for run in runs:
        require(run["head_sha"]==before["head"])
        observed.setdefault(run["name"],[]).append(run["conclusion"] if run["status"]=="completed" else "pending")
    require(before==snapshot(),"PR changed during the query.")
    return dict(before,repo=repo,number=number,at=now(),checks=observed,partial=len(runs)!=checks["total_count"])


def compare(row,head,branch,checks):
    require(checks and all(checks) and branch)
    issues = []
    if row["head"]!=sha(head):
        issues.append("Head modified")
    if row["branch"]!=branch:
        issues.append("Objective modified")
    if row["draft"] or row["state"]!="open" or row["merged"]:
        issues.append("Design or closed")
    if row["partial"]:
        issues.append("Incomplete checklist")
    issues.extend(k for k in checks if row["checks"].get(k)!=["success"])
    return issues


def panel(c):
    if c.op:
        c.access(admin=True)
        require(c.op=="read" and c.incoming and not c.incoming.get("error"))
        row = c.incoming
        require(row["repo"]==c.store.projects[c.key]["repository"])
        checks = [x.strip() for x in c.fields["Checks"].split(",")]
        require(len(checks)<=30 and all(len(k)<=180 for k in checks))
        plan = dict(head=c.fields["Head"],branch=c.fields["Target"],checks=checks)
        issues = compare(row,**plan)
        c.save("merge_observation",str(row["number"]),dict(row,plan=plan,issues=issues))
    yield card("Compare PR with GitHub","Instantaneous snapshot · maximal 100 Check runs · No merge release",
               actions=[choice("Retrieve status","read",**{"PR":"42","Head":"40 Hex marker",
                                                        "Target":"main","Checks":"test, build"})] if c.admin else [])
    for row in c.all("merge_observation")[:50]:
        yield report(f"PR #{row['number']} · "+("Derogation" if row["issues"] else "The plan is in accordance"),
                     row,row["head"],row["branch"],"Merged" if row["merged"] else row["state"],
                     *row["issues"],url=f"https://github.com/{row['repo']}/pull/{row['number']}")


def portfolio(c):
    require(not c.op)
    rows = {}
    for project,info in c.store.projects.items():
        if not info.get("available", True) or not (c.admin or project in c.user["projects"]):
            continue
        def count(kind):
            return c.db.execute("SELECT COUNT(*) FROM operations WHERE project=? AND kind=?",
                                (project,kind)).fetchone()[0]
        rows[project] = dict(runs=count("run"),reports=count("lab"),pulls=count("merge_observation"))
    yield report("Project portfolio",rows,f"{len(rows)} visible projects",
                 f"{sum(x['runs'] for x in rows.values())} Order runs")
    for project,data in sorted(rows.items()):
        yield card(project,f"{data['reports']} Stages with stored reports",
                   f"{data['runs']} Runs · {data['pulls']} Matched pull requests")
