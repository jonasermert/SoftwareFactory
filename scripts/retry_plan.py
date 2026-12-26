from scripts import runtime_profile, budgets
from scripts.ops_core import require,button,card,enqueue,CHECKS
from scripts.work_orders import digest


def selection(job,profile):
    same=bool(profile and profile.get("tools",{}).get("git") and profile==job.get("profile"))
    keep=[]
    missing=[]
    for step in CHECKS:
        result=job["results"].get(step)
        if same and not missing and result and result.get("ok") and result.get("end"):
            keep.append(step)
        else:
            missing.append(step)
    return keep,missing


def panel(c):
    require(c.op in ("","preview","confirm"))
    if c.op:
        c.access()
    found=False
    for job in c.all("run"):
        if job["state"] not in ("failed","cancelled"):
            continue
        ident=job["id"]
        title=f"#{job['task']} · {ident}"
        prior=next((x for x in c.all("run") if x["parent"]==ident),None)
        if prior:
            yield card(title,"Subsequent operation · "+prior["id"])
            if c.ref==ident:
                found=True
            continue
        if c.ref!=ident or not c.op:
            yield card(title,job["state"],actions=[button("Preview","preview",ident)] if c.operator else [])
            continue
        found=True
        doc,token=c.approved(job["task"])
        require(token==job["approval"] and doc["commit"]==job["head"],"Release or Commit Modified.")
        profile=runtime_profile.current(c)
        require(profile,"Working copy missing.")
        keep,missing=selection(job,profile)
        require(missing,"All steps already taken.")
        quote=budgets.estimate(dict(checks=missing))
        budgets.verify(c,dict(checks=missing))
        preview=digest([job,profile,token,missing,c.get("limit","EUR")])
        if c.op=="confirm":
            require(c.fields.get("preview")==preview,"Changed environment or selection.")
            child=enqueue(c,doc,token,ident,missing,expectedProfile=profile["sha256"])
            yield card(title,"Subsequent order · "+child["id"])
        else:
            yield card(title,"Reusable · "+(", ".join(keep) or "None"),
                       "Requirements · "+", ".join(missing),
                       f"Estimation · {quote['seconds']} s · 0 Cent EUR",
                       actions=[dict(button("Subsequent order, single-row","confirm",ident),fixed={"preview":preview})])
    if c.op:
        require(found,"Run not available.")
