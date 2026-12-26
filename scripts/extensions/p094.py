"""Phase 94 · Prepare complete profile restart with restart sample."""
import argparse, json, sqlite3, tempfile, time
from pathlib import Path
from contextlib import closing
from .common import card, choice, digest, report, require, version, now
from scripts.desktop_storage import readonly, checksum

TITLE = "Profile removal"
TABLES=("tasks","work_orders","task_events","board_views","milestones","milestone_tasks","issue_links")
KINDS=("metrics","baseline","rehearsal","matrix","api","onboarding","slo","limit","sources","layout","reader","keyboard","consumer","sdk")
EXCLUDED=["Accounts and meetings","Checkouts","Computer bindings","Queue","Approvals","Private views up to account allocation","Other evidence"]


def snapshot(db, tables):
    """Use one SQLite snapshot for all tables without ending an outer transaction."""
    own = not db.in_transaction
    if own:
        db.execute("BEGIN")
    try:
        # Private saved views must never be serialized into portable JSON.
        return _snapshot(db, tuple(t for t in tables if t!="board_views"))
    finally:
        if own:
            db.rollback()


def _snapshot(db, tables):
    names={r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
    result={}
    for table in tables:
        if table in names:
            cursor=db.execute("SELECT * FROM "+table)
            result[table]=[dict(zip([v[0] for v in cursor.description],row)) for row in cursor]
    if "operations" in names:
        result["operations"]=[dict(project=p,kind=k,id=i,body=json.loads(b)) for p,k,i,b in
                              db.execute("SELECT project,kind,id,body FROM operations") if k in KINDS]
    return result


def rehearsal(data, folder):
    started = time.monotonic_ns()
    entries=[]
    allowed = (set(TABLES) | {"operations","days","incidents"}) - {"board_views"}
    require(set(data) <= allowed)
    for key,rows in data.items():
        dest=folder/(key+".json")
        with dest.open("x",encoding="utf-8") as file:
            json.dump(rows,file,ensure_ascii=False,allow_nan=False)
        sensitivity = "operational" if key in ("days","incidents") else "project-private"
        entries.append(dict(classification=sensitivity,name=dest.name,size=dest.stat().st_size,sha256=checksum(dest),count=len(rows)))
    plan=dict(schema=1,entries=entries,excluded=EXCLUDED,paused=True,
              rollback="Discard the target and start the unchanged source profile again.")
    verify(folder,plan,data)
    plan["imported"]=restore(data,folder/"profile")
    plan["restoreMs"] = (time.monotonic_ns()-started)//1000000
    plan["countDifferences"] = {Path(item["name"]).stem:item["count"]-plan["imported"].get(
                                Path(item["name"]).stem,0) for item in entries}
    require(not any(plan["countDifferences"].values()))
    with (folder/"manifest.json").open("x",encoding="utf-8") as file:
        json.dump(plan,file,ensure_ascii=False,indent=2)
    return plan


def verify(folder,plan,data):
    require(plan["paused"] and plan["schema"]==1)
    restored={}
    for item in plan["entries"]:
        path=folder/item["name"]
        require(path.parent==folder and not path.is_symlink() and path.is_file() and path.stat().st_size==item["size"] and checksum(path)==item["sha256"])
        require(path.stem not in restored)
        restored[path.stem]=json.loads(path.read_text(encoding="utf-8"))
        require(len(restored[path.stem])==item["count"])
    require(restored==data)


def restore(data,target):
    """Build fresh tables only. No source SQL, credentials, decisions or live queue."""
    from scripts.tasks import TaskBoard
    from scripts.ops_core import schema
    from scripts.desktop_storage import COLUMNS
    target.mkdir(mode=0o700)
    path=target/"board.sqlite3"
    from scripts.access import Access
    Access(path,{})
    TaskBoard(path,{},set())
    counts={}
    def insert(db,table,columns):
        rows=data.get(table,[])
        names=columns.split(",")
        values=[[row[k] for k in names] for row in rows]
        db.executemany(f"INSERT INTO {table}({columns}) VALUES("+",".join("?" for _ in names)+")",values)
        actual=db.execute(f"SELECT {columns} FROM {table}").fetchall()
        require(sorted(map(repr,actual))==sorted(repr(tuple(v)) for v in values))
        counts[table]=len(actual)
    with closing(sqlite3.connect(path)) as db,db:
        db.execute("PRAGMA foreign_keys=ON")
        schema(db)
        for table in TABLES:
            if table!="board_views":
                insert(db,table,COLUMNS[table])
        for item in data.get("operations",[]):
            require(item["kind"] in KINDS)
            db.execute("INSERT INTO operations VALUES(?,?,?,?)",(item["project"],item["kind"],item["id"],json.dumps(item["body"])))
        counts["operations"]=db.execute("SELECT COUNT(*) FROM operations").fetchone()[0]
        require(counts["operations"]==len(data.get("operations",[])))
        require(not db.execute("PRAGMA foreign_key_check").fetchall())
        require(db.execute("PRAGMA integrity_check").fetchone()==("ok",))
        require(db.execute("SELECT count(*) FROM sessions").fetchone()==(0,))
        require(db.execute("SELECT count(*) FROM accounts").fetchone()==(0,))
        require(db.execute("SELECT count(*) FROM order_decisions").fetchone()==(0,))
    if "days" in data or "incidents" in data:
        with closing(sqlite3.connect(target/"web-status.db")) as db,db:
            db.execute("CREATE TABLE days(day TEXT,component TEXT,passed INTEGER,total INTEGER,last INTEGER,PRIMARY KEY(day,component))")
            db.execute("CREATE TABLE incidents(component TEXT,started INTEGER,ended INTEGER,PRIMARY KEY(component,started))")
            insert(db,"days","day,component,passed,total,last")
            insert(db,"incidents","component,started,ended")
    return counts


def panel(c):
    if not c.admin:
        yield card("Profile sample only for admins")
        return
    if c.op=="probe":
        data=snapshot(c.db,TABLES)
        status=c.store.state/("desktop-status.db" if c.store.overview.desktop else "web-status.db")
        if status.is_file():
            with closing(readonly(status)) as db:
                data.update(snapshot(db,("days","incidents")))
        with tempfile.TemporaryDirectory() as folder:
            plan=rehearsal(data,Path(folder))
        version(c,"moveProbe",dict(plan,time=now()))
    yield card("Overall profile · isolated sample","Goal remains offline. Reassignment",*EXCLUDED,actions=[choice("Create a sample","probe")])
    for plan in c.all("moveProbe")[:3]:
        yield report("Verified copy",plan,plan["rollback"],*[f"{i['name']} · {i['count']} Entries · {i['size']} Byte" for i in plan["entries"]])


def example(t):
    from scripts.access import Denied
    with tempfile.TemporaryDirectory() as f:
        data={"tasks":[dict(id=1,project="test",title="Test",state="todo",revision=1,details="{}")]}
        folder=Path(f)
        plan=rehearsal(data,folder)
        t.assertEqual(plan["imported"]["tasks"],1)
        t.assertEqual(plan["imported"]["operations"],0)
        path=folder/"tasks.json"
        path.write_text("[]")
        t.assertRaises(Denied,verify,folder,plan,data)
        path.unlink()
        t.assertRaises(Denied,verify,folder,plan,data)


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("board",type=Path)
    p.add_argument("destination",type=Path)
    p.add_argument("--status",type=Path)
    args=p.parse_args()
    with closing(readonly(args.board)) as db:
        data=snapshot(db,TABLES)
    if args.status:
        with closing(readonly(args.status)) as status:
            data.update(snapshot(status,("days","incidents")))
    require(not args.destination.exists() and not args.destination.is_symlink())
    with tempfile.TemporaryDirectory(dir=args.destination.parent) as tmp:
        result=Path(tmp)/"transfer"
        result.mkdir(mode=0o700)
        plan=rehearsal(data,result)
        if args.status and args.status.name=="desktop-status.db":
            (result/"profile/web-status.db").rename(result/"profile/desktop-status.db")
        require(not args.destination.exists())
        result.rename(args.destination)
    print(json.dumps(plan,indent=2))
