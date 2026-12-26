"""Event offsets track receipt order, independent of worker timestamps."""
from datetime import datetime, timezone
import json
from scripts.ops_core import card, button, require, CHECKS, STATES


def emit(records, job):
    for step, value in job["results"].items():
        if step not in CHECKS:
            continue
        put(records, job, step, "qa", value["start"], value["end"], "passed" if value["ok"] else "failed")
    if job.get("active"):
        put(records,job,job["active"],"qa",job["stepStart"],None,"running")
    put(records,job,"run","foreman",job.get("started",job["created"]),job.get("ended"),job["state"])


def put(records, job, step, worker, start, end, state):
    require(worker in ("foreman","qa","reviewer","security") and step in (*CHECKS,"run")
            and state in STATES and (end is None or end>=start))
    event=dict(run=job["id"],task=job["task"],version=job["version"],worker=worker,step=step,
               start=start,end=end,state=state,wait=max(0,job.get("started",job["created"])-job["created"]))
    if not records.get("event",fingerprint(event)):
        records.save("event", fingerprint(event), event)


def fingerprint(event):
    from scripts.work_orders import digest
    return digest(event)


def read(records, cursor=0):
    return [(i,json.loads(v)) for i,v in records.db.execute(
        "SELECT rowid,body FROM operations WHERE project=? AND kind='event' AND rowid>? ORDER BY rowid",
        (records.key,cursor))]


def panel(c):
    require(c.op in ("","report"))
    if c.op:
        job=c.get("run",c.ref)
        require(job)
        report=dict(run=job["id"],head=job["head"],steps=job["results"],state=job["state"])
        yield card("Check report · "+job["id"],job["head"],*[k+(" ✓" if v["ok"] else " ×")
            for k,v in job["results"].items()],export=json.dumps(report,indent=2))
    seq=read(c,c.cursor)
    latest={}
    for offset,event in seq:
        key=(event["run"],event["worker"],"Gap" if event["state"]=="interrupted" else event["step"])
        if key not in latest or not latest[key]["end"] or event["end"]:
            latest[key]=event
        c.next_cursor=offset
    for (run,worker,step),e in sorted(latest.items(),key=lambda x:x[1]["start"],reverse=True):
        def stamp(t):
            return datetime.fromtimestamp(t,timezone.utc).isoformat(timespec="milliseconds")
        end=stamp(e["end"]) if e["end"] else "open"
        duration=f"{e['end']-e['start']:.3f} s" if e["end"] else "…"
        yield card(f"#{e['task']} v{e['version']} · {worker} · {step}",run,STATES[e["state"]],
                   f"{stamp(e['start'])} → {end}",f"Waiting period {e['wait']:.2f} s · Duration {duration}",
                   "Gap · No final statement" if e["state"]=="interrupted" else None,
                   eventKey=":".join((run,worker,step)),finished=bool(e["end"]),at=e["start"],
                   actions=[button("Open test report","report",run)])
