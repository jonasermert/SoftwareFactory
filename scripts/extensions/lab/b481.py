"""Factory operation and restoration · 481–490."""
import sqlite3
import tempfile
from pathlib import Path
import subprocess
import sys
import json
import hashlib


def restore_copy(source,destination):
    """SQLite backup into a new profile, never overwrite a production profile."""
    src = Path(source).resolve(strict=True)
    target = Path(destination)
    if target.exists() or target.is_symlink():
        raise FileExistsError(target)
    from contextlib import closing
    with src.open("rb") as stream:
        if stream.read(16) != b"SQLite format 3\x00":
            raise ValueError("invalid SQLite header")
    with tempfile.TemporaryDirectory(dir=target.parent) as temp:
        file = Path(temp)/"profile.sqlite"
        with closing(sqlite3.connect(src.as_uri()+'?mode=ro',uri=True)) as db, closing(sqlite3.connect(file)) as copy:
            db.backup(copy)
            if copy.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                raise ValueError("invalid backup")
            tables = [r[0] for r in copy.execute("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name")]
        target.mkdir()
        file.rename(target/file.name)
    return dict(integrity="ok",tables=tables)


def process_drill():
    with tempfile.TemporaryDirectory() as d:
        writer = 'from pathlib import Path; Path("part").write_bytes(b"partial"); raise SystemExit(2)'
        reader = 'from pathlib import Path; print(int(Path("part").exists() and not Path("complete").exists()))'
        failed = subprocess.run([sys.executable,'-I','-c',writer],cwd=d,timeout=10)
        state = subprocess.check_output([sys.executable,'-I','-c',reader],cwd=d,timeout=10)
        return failed.returncode==2 and state.strip()==b'1'

TITLE = "Factory operation and restoration"


def setup(required, host):
    """Check Runtime, SDKs, Memory, Ports and Shared Folders Before Setting Up."""
    if "candidates" in host:
        result = setup(required,{k:v for k,v in host.items() if k != "candidates"})
        options = sorted({p for p in host["candidates"] if type(p) is int and 0 < p <= 65535}
                         - set(host["busy"]) - set(required["ports"]))
        result["alternatives"] = {str(port):options[i] if i<len(options) else None
                                  for i,port in enumerate(result["ports"])}
        return result
    return dict(missing=[k for k in ('sdk','runtime') if required[k]!=host.get(k)],ports=sorted(set(required['ports'])&set(host['busy'])),folders=sorted(set(required['folders'])-set(host['folders'])),shortfall=max(0,required['free']-host['free']))


def portable(settings):
    """Distinguish Transportable Settings of Computer-Based Paths and Logins."""
    return dict(portable={k:v for k,v in settings.items() if k in ('theme','locale','density') and isinstance(v,str)},local=sorted(set(settings)-{'theme','locale','density'}))


def migration(profile, rename, expected):
    """Open a copy of the profile with the new schema and compare test reports."""
    out = {rename.get(k,k):v for k,v in profile.items()}
    if len(out)!=len(profile):
        raise ValueError('collision')
    return dict(copy=out,matches=out==expected)


def retention(backups, limit, count):
    """Plan local backups with storage, storage limit and visible last success."""
    if limit < 0 or count < 0 or any(b[1] < 0 for b in backups):
        raise ValueError("invalid retention policy")
    valid = sorted([b for b in backups if b[2] is True],reverse=True)
    keep,used = [],0
    for t,size,_ in valid:
        if len(keep)<count and used+size<=limit:
            keep.append(t)
            used += size
    if valid and valid[0][0] not in keep:
        return dict(last=valid[0][0],keep=[valid[0][0]],bytes=valid[0][1],latest_at_risk=True,
                    blocked=True)
    return dict(last=valid[0][0] if valid else None,keep=keep,bytes=used,latest_at_risk=bool(valid and valid[0][0] not in keep))


def restore(source, target, expected, actual):
    """Import a selected backup into a separate profile and check the stock."""
    if not target or target==source:
        raise ValueError('target')
    return {k:[expected.get(k),actual.get(k)] for k in sorted(set(expected)|set(actual)) if expected.get(k)!=actual.get(k)}


def resume(jobs, receipts, available):
    """Match open orders with confirmed receipts and reachable replacement computers."""
    return {k:('acknowledged' if k in receipts else 'reconcile' if available else 'wait') for k in jobs}


def late(generation, deliveries):
    """Test interrupted transmissions and delayed results with separate local processes."""
    seen,out = set(),[]
    for key,g,complete in deliveries:
        status = 'late' if g!=generation else 'partial' if complete is not True else 'duplicate' if key in seen else 'accept'
        if status=='accept':
            seen.add(key)
        out.append(status)
    return out


def archive(project, before, records):
    """Transfer completed evidence according to project and storage rule into an auditable archive."""
    rows = [row[3] for row in records if row[0]==project and row[1]<before and row[2] is True
            and (len(row)==4 or (len(row)==5 and row[4] is False))]
    raw = json.dumps(rows,sort_keys=True)
    return dict(project=project,records=rows,sha256=hashlib.sha256(raw.encode()).hexdigest())


def witness(operator, tester, checks):
    """An independent person performs installation, backup and resumption on the test profile."""
    if "steps" in checks:
        result = witness(operator,tester,checks["steps"])
        result.update(seconds=checks["seconds"],help=checks["help"])
        return result
    return dict(independent=bool(operator and tester and tester.strip().casefold()!=operator.strip().casefold()),missing=[k for k in ('install','restore','resume') if checks.get(k) is not True])


def hosts(targets, reports, max_seconds):
    """Bringing backup, restart times and open operational risks together via the target hosts."""
    return dict(missing=sorted(set(targets)-set(reports)),risks={h:r+(['backup'] if ok is not True else [])+(['timeout'] if t>max_seconds else []) for h,(ok,t,r) in reports.items() if h in targets})


TOOLS = {
    481: (688, "Check installation on a fresh host", setup, "{\"required\":{\"sdk\":\"3\",\"runtime\":\"py\",\"ports\":[80],\"folders\":[\"data\"],\"free\":100},\"host\":{\"sdk\":\"3\",\"runtime\":\"py\",\"busy\":[80],\"folders\":[\"data\"],\"free\":80}}"),
    482: (689, "Compare configuration between hosts", portable, "{\"settings\":{\"theme\":\"dark\",\"token\":\"private\",\"root\":\"/home\"}}"),
    483: (690, "Change of version of the factory test in advance", migration, "{\"profile\":{\"old\":3},\"rename\":{\"old\":\"new\"},\"expected\":{\"new\":3}}"),
    484: (692, "Manage Automatic Security Windows", retention, "{\"backups\":[[1,10,true],[2,20,true],[3,12,false]],\"limit\":25,\"count\":2}"),
    485: (691, "Proof of recovery periodically", restore, "{\"source\":\"primary\",\"target\":\"test\",\"expected\":{\"jobs\":10},\"actual\":{\"jobs\":9}}"),
    486: (693, "Reassignment of test computer after failure", resume, "{\"jobs\":[\"a\",\"b\"],\"receipts\":[\"a\"],\"available\":[\"r1\"]}"),
    487: (694, "Rehearse network separation between Factory and Runner", late, "{\"generation\":2,\"deliveries\":[[\"a\",1,true],[\"a\",2,false],[\"a\",2,true],[\"a\",2,true]]}"),
    488: (695, "Archive operating data in a data-saving manner", archive, "{\"project\":\"a\",\"before\":5,\"records\":[[\"a\",1,true,\"report\"],[\"b\",2,true,\"other\"]]}"),
    489: (696, "Checking third party restart manual", witness, "{\"operator\":\"a\",\"tester\":\"b\",\"checks\":{\"install\":true,\"restore\":true}}"),
    490: (697, "Evaluate the operational readiness of the overall system", hosts, "{\"targets\":[\"win\",\"linux\"],\"reports\":{\"win\":[true,30,[\"disk\"]]},\"max_seconds\":20}"),
}
