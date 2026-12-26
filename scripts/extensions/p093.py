"""Phase 93 · Control storage and record keeping."""
from pathlib import Path
import os, shutil, tempfile
from .common import now, digest, card, choice, require, report, version
from scripts.desktop_storage import checksum

TITLE = "Storage and storage"


def inventory(root, protected, active, stamp):
    rows=[]
    if not root.is_dir() or root.is_symlink() or root.parent.is_symlink():
        return rows
    for f in sorted(root.iterdir()):
        try:
            s=f.lstat()
            if f.is_symlink() or not f.is_file() or s.st_nlink!=1:
                rows.append(dict(name=f.name,reason="Link or special file"))
                continue
            age=(stamp-int(s.st_mtime))//86400
            reason=("Active" if active else "Reserved" if f.suffix not in (".tmp",".log")
                    else "Younger than 30 Days" if age<30 else "")
            sha=checksum(f) if not reason else None
            if sha and (sha in protected or f.name in protected):
                reason="Referenced"
            rows.append(dict(name=f.name,size=s.st_size,type=f.suffix,days=age,reason=reason,
                             sha=sha,mtime=s.st_mtime_ns,inode=s.st_ino))
        except OSError:
            rows.append(dict(name=f.name,reason="Not legible"))
    return rows


def grouped(rows):
    groups={}
    for row in rows:
        kind=row.get("type","unknown")
        purpose={".log":"Protocol",".tmp":"Temporary",".zip":"Archive",".sqlite3":"Backup"}.get(kind,"Evidence")
        age="unknown" if "days" not in row else "from 30 Days" if row["days"]>=30 else "Under30 Days"
        item=groups.setdefault((kind,age,purpose),dict(type=kind,age=age,purpose=purpose,count=0,bytes=0))
        item["count"]+=1
        item["bytes"]+=row.get("size",0)
    return list(groups.values())


def clean(root, snapshot, current):
    removed, skipped=[],[]
    for row in snapshot:
        if row.get("reason") or row not in current:
            skipped.append(row["name"])
            continue
        try:
            file=root/row["name"]
            if root.parent.is_symlink() or root.is_symlink() or file.is_symlink() or file.parent!=root:
                skipped.append(row["name"])
                continue
            stat=file.lstat()
            if stat.st_nlink!=1 or stat.st_ino!=row["inode"] or checksum(file)!=row["sha"]:
                skipped.append(row["name"])
                continue
            file.unlink()
            removed.append(row["name"])
        except OSError:
            skipped.append(row["name"])
    return dict(removed=removed,skipped=skipped)


def panel(c):
    root=c.store.state/"evidence"/c.key
    require(Path(c.key).name==c.key and c.key not in ("",".",".."))
    active=any(x.get("state") not in ("passed","failed","cancelled") for x in c.all("run"))
    refs=" ".join(row[0] for row in c.db.execute("SELECT body FROM operations WHERE kind NOT IN ('retention','cleanup')"))
    refs+=" "+" ".join(str(row[0]) for row in c.db.execute("SELECT evidence FROM order_decisions"))
    stamp=now()
    rows=inventory(root,refs,active,stamp)
    gain=sum(r["size"] for r in rows if not r["reason"])
    if c.op:
        c.access(admin=True)
        if c.op=="preview":
            ref=version(c,"retention",dict(rows=rows,time=stamp,user=c.user["name"]))
            yield report("Admin Preview",rows,*[r["name"]+" · "+(r["reason"] or "Removal") for r in rows],
                         actions=[choice("Selection Remove Final","delete",ref)] if gain else [])
        elif c.op=="delete":
            old=c.get("retention",c.ref)
            require(old and old["user"]==c.user["name"] and 0<=stamp-old["time"]<300 and not c.get("usedPreview",c.ref))
            outcome=clean(root,old["rows"],rows)
            c.save("usedPreview",c.ref,True)
            rows=inventory(root,refs,active,stamp)
            gain=sum(r["size"] for r in rows if not r["reason"])
            version(c,"cleanup",dict(outcome,time=stamp,user=c.user["name"]))
    yield report("Identification folder · "+c.key,dict(project=c.key,groups=grouped(rows),files=rows,time=stamp),
                 *[str(v) for v in grouped(rows)],
                 f"{shutil.disk_usage(c.store.state).free} Byte free · {gain} Byte erasable · {stamp}",
                 "Only single .log and .tmp 30 Days",actions=[choice("Preview","preview")] if c.admin else [])
    for event in c.all("cleanup")[:5]:
        yield report("Cleaning",event,"Removed "+str(event["removed"]),"Skipped "+str(event["skipped"]))


def example(t):
    with tempfile.TemporaryDirectory() as path:
        root=Path(path)
        for name in ("a.log","b.tmp","c.log","backup.zip"):
            (root/name).write_text(name)
            os.utime(root/name,(1,1))
        t.assertEqual(sum(v["count"] for v in grouped(inventory(root,"",False,4000000))),4)
        from unittest.mock import patch
        with patch(__name__+".checksum",side_effect=PermissionError()):
            t.assertTrue(all(v["reason"] for v in inventory(root,"",False,4000000)))
        if os.name!="nt":
            link=root/"alias.log"
            link.symlink_to(root/"c.log")
            t.assertTrue(next(v for v in inventory(root,"",False,4000000) if v["name"]==link.name)["reason"])
            link.unlink()
        before=inventory(root,"c.log",False,4000000)
        (root/"a.log").write_text("new")
        result=clean(root,before,inventory(root,"c.log",False,4000000))
        t.assertEqual(result["removed"],["b.tmp"])
        t.assertEqual(len(result["skipped"]),3)
