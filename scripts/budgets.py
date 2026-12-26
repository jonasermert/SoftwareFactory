"""Cumulative project budgets in seconds and integer minor currency units."""
import math
from scripts.access import audit
from scripts.ops_core import require, card, button


def estimate(job):
    return dict(seconds=len(job["checks"])*5, cents=job.get("estimate",0),
                currency=job.get("currency","EUR"))


def totals(r, currency):
    rows=[v for v in r.all("usage") if v["currency"]==currency]
    return (sum(v["seconds"] for v in rows),sum(v["cents"] or 0 for v in rows),
            sum(v["cents"] is None for v in rows))


def verify(r,job):
    price=estimate(job)
    code=price["currency"]
    limit=r.get("limit",code)
    if limit:
        seconds,cents,unknown=totals(r,code)
        require(not unknown and price["cents"] is not None,"Costs unknown · Testing required.")
        require(seconds+price["seconds"]<=limit["seconds"],"Time budget exhausted.")
        require(cents+price["cents"]<=limit["cents"],"Cost limit reached · "+code)


def reserve(r,job):
    if r.get("usage",job["id"]):
        return
    verify(r,job)
    r.save("usage",job["id"],dict(estimate(job),run=job["id"],reserved=True))


def settle(r,job):
    item=r.get("usage",job["id"])
    if item and item["reserved"]:
        seconds=max(0,math.ceil(job["ended"]-job["started"])) if "started" in job else 0
        item.update(reserved=False,seconds=seconds,cents=job.get("actual",None if job.get("node") else 0))
        r.save("usage",job["id"],item)


def panel(c):
    if c.op:
        c.access(admin=True)
        require(c.op=="limit")
        code=c.fields["Currency"]
        require(code in ("EUR","USD"))
        seconds,cents,warning=[int(c.fields[k]) for k in ("Seconds","Cent","Warning off %")]
        require(0<seconds<=10**9 and 0<=cents<=10**12 and 1<=warning<=100)
        c.save("limit",code,dict(seconds=seconds,cents=cents,warning=warning))
        audit(c.db,c.user["name"],"budget.set",f"{c.key}/{code}/{seconds}/{cents}/{warning}")
    if c.admin:
        yield card("Change project limit","Cumulative per currency. Local Git Exams Cost 0 Cent.",
                   actions=[button("Save limit","limit",fields={"Currency":["EUR","USD"],
                           "Seconds":"3600","Cent":"1000","Warning off %":"80"})])
    for code in ("EUR","USD"):
        t,m,n=totals(c,code)
        limit=c.get("limit",code)
        lines=[f"Booked and reserved · {t} s · {m} Cent · {n} unknown"]
        if limit:
            lines.append(f"Available · {limit['seconds']-t} s · {limit['cents']-m} Cent · Warning threshold {limit['warning']} %")
            if n or max(t/limit["seconds"],m/max(limit["cents"],1))*100>=limit["warning"]:
                lines.append("Alert threshold or unexplained costs")
        else:
            lines.append("No limit configured")
        yield card(code,*lines)
    for job in c.all("run"):
        v=c.get("usage",job["id"])
        price=estimate(job)
        yield card(f"#{job['task']} · "+job["id"],f"Estimation · {price['seconds']} s · {price['cents']} Cent {price['currency']}",
                   ("Reserved" if v["reserved"] else "Measured")+f" · {v['seconds']} s · "+
                   ("Costs unknown" if v["cents"] is None else str(v["cents"])+" Cent") if v else "No booking yet",
                   job.get("reason"))
