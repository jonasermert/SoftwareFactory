"""Phase 95 · Sampling of operational failures in an isolated test environment."""
import json, sqlite3, tempfile, time
from pathlib import Path
from contextlib import closing
from .common import choice, report, version, now

TITLE = "Disturbance samples"
FAULTS=("API offline","Transfer unterbrochen","Storage full","Test machine stopped")


def drill(fault):
    from scripts.tasks import TaskBoard
    from scripts.ops_core import schema,Records,recover
    from scripts.recovery import Outbox
    with tempfile.TemporaryDirectory() as folder:
        db=Path(folder)/"board.sqlite3"
        TaskBoard(db,{},set())
        out=Outbox(db.parent/"pending.sqlite3")
        out.add({"op":"progress","step":"tree"})
        events=["Secured card"]
        received=set()
        def send(msg):
            if msg["op"]=="sync":
                return dict(received=list(received),cancel=False)
            received.add(msg["event"])
            return dict(event=msg["event"],cancel=False)
        def fail(msg):
            if fault==FAULTS[0]:
                raise ConnectionError()
            reply=send(msg)
            if msg["op"]!="sync":
                raise EOFError()
            return reply
        with closing(sqlite3.connect(db)) as conn:
            schema(conn)
            conn.execute("INSERT INTO tasks(project,title) VALUES('probe','Test')")
            store=Records(conn,"probe")
            job=dict(id="probe",task=1,version=1,results={},created=time.time(),state="waiting")
            store.save("run","probe",job)
            conn.commit()
            try:
                with conn:
                    if fault in FAULTS[:2]:
                        out.flush(fail)
                    if fault==FAULTS[2]:
                        pages=conn.execute("PRAGMA page_count").fetchone()[0]
                        conn.execute(f"PRAGMA max_page_count={pages}")
                        conn.execute("UPDATE tasks SET title=zeroblob(1048576)")
                    if fault==FAULTS[3]:
                        store.save("run","probe",dict(job,state="running",started=time.time()))
                        conn.commit()
                        raise InterruptedError()
            except (OSError, EOFError, sqlite3.OperationalError) as error:
                events.append(str(error) or type(error).__name__)
        start=time.monotonic_ns()
        out.flush(send)
        out.flush(send)
        with closing(sqlite3.connect(db)) as conn, conn:
            store=Records(conn,"probe")
            item=store.get("run","probe")
            saved=item["state"]
            recover(conn)
            rows=[r["state"] for r in store.all("run")]
            cards=conn.execute("SELECT title FROM tasks").fetchall()
            votes=conn.execute("SELECT count(*) FROM order_decisions").fetchone()[0]
        expected="interrupted" if fault==FAULTS[3] else "waiting"
        ok=rows==[expected] and cards==[("Test",)] and not votes and len(received)==1 and len(events)==2
        events.append("Reopened")
        return dict(fault=fault,events=events,expected=expected,saved=saved,actual=rows,
                    cards=len(cards),decisions=votes,receipts=len(received),
                    recoveryMs=(time.monotonic_ns()-start)/1e6,ok=ok,next="None" if ok else "Checking the data")


def panel(c):
    if c.op=="test":
        version(c,"rehearsal",dict(time=now(),results=[drill(f) for f in FAULTS]))
    yield report("Isolated SQLite test profile",FAULTS,*FAULTS,actions=[choice("Starting samples","test")] if c.operator else [])
    for item in c.all("rehearsal")[:3]:
        yield report(str(item["time"]),item,*[f"{r['fault']} · {r['saved']} → {r['expected']} · {r['recoveryMs']:.2f} ms · {r['next']}" for r in item["results"]])


def example(t):
    for fault in FAULTS:
        t.assertTrue(drill(fault)["ok"])


if __name__=="__main__":
    runs=[drill(f) for f in FAULTS]
    print(json.dumps(runs,indent=2))
    raise SystemExit(int(not all(r["ok"] for r in runs)))
