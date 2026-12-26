"""Read-only, dated observation. Never grants pilot or release approval."""
import json
from scripts.coordination import MANIFEST
from scripts.campaign import plan
from scripts.ops_core import require,card


def evaluate(items, rows):
    done=set()
    for item in items:
        key=item["project"]
        row=next((r for r in rows if r["project"]==key),{})
        reasons=[]
        if not set(item["after"])<=done:
            reasons.append("Previous Previous posts not taken down")
        if any(row.get(k)!=item.get(k) for k in ("issue","pr","base","branch")) or row.get("head")!=item["spec"]:
            reasons.append("Deviates from the manifest")
        if row.get("merged") and row.get("head")==item["spec"]:
            reasons.append("Only specification merged")
        if not row.get("reviews"):
            reasons.append("Independent review is missing")
        if not row.get("regression") or not row.get("worker"):
            reasons.append("Regression test or worker history missing")
        if not reasons:
            done.add(key)
        yield key,reasons


def panel(c):
    require(not c.op)
    data=json.loads(MANIFEST.with_name("pilot-observation.json").read_text(encoding="utf-8"))
    items=plan(MANIFEST)
    for item,(key,reasons) in zip(items,evaluate(items,data["rows"])):
        if not c.admin and key not in c.user["projects"]:
            continue
        r=next(row for row in data["rows"] if row["project"]==key)
        yield card(key+" · "+("Deferred" if reasons else "Check separate release"),
            "GitHub-Beobachtung · "+data["asOf"],f"Issue #{r['issue']} · {r['branch']} → {r['base']}",
            r["head"],"Merge · "+r["merged"],*reasons,r["intervention"],"Costs unknown · No warp run is taken",
            url=f"https://github.com/{item['repository']}/pull/{item['pr']}",export=json.dumps(r,indent=2))
