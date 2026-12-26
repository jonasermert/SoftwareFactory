"""Offline test fixture. No production endpoints, credentials or user data."""
from contextlib import closing, contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import sqlite3
import tempfile
from threading import Thread
from urllib.request import Request, urlopen
from urllib.error import HTTPError

from .b481 import restore_copy


def open_db(path):
    db = sqlite3.connect(path)
    db.executescript("""
        CREATE TABLE IF NOT EXISTS notes(id TEXT PRIMARY KEY, rev INTEGER, body TEXT);
        CREATE TABLE IF NOT EXISTS queue(seq INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS receipts(token TEXT PRIMARY KEY, payload TEXT, result TEXT);
    """)
    return db


def apply(db, change):
    """Serialize writers and commit a receipt before acknowledging."""
    payload = json.dumps(change,sort_keys=True)
    with db:
        db.execute("BEGIN IMMEDIATE")
        row = db.execute("SELECT payload,result FROM receipts WHERE token=?",(change["token"],)).fetchone()
        if row:
            return (200,json.loads(row[1])) if row[0]==payload else (409,{"code":"key_reuse"})
        current = db.execute("SELECT rev FROM notes WHERE id=?",(change["id"],)).fetchone()
        rev = current[0] if current else 0
        if rev != change["base"]:
            return 409,dict(code="conflict",rev=rev)
        result = dict(id=change["id"],rev=rev+1,body=change["body"])
        db.execute("INSERT OR REPLACE INTO notes VALUES(:id,:rev,:body)",result)
        db.execute("INSERT INTO receipts VALUES(?,?,?)",(change["token"],payload,json.dumps(result)))
        return 200,result


@contextmanager
def endpoint(path):
    with closing(open_db(path)):
        pass

    class Handler(BaseHTTPRequestHandler):
        def log_message(self,*args):
            pass

        def do_POST(self):
            if self.path!="/notes" or not 1<=int(self.headers.get("Content-Length",0))<=4096:
                return self.send_error(400)
            try:
                value = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                if type(value) is not dict or set(value)!={"id","body","base","token"}:
                    raise ValueError()
                if not all(type(value[k]) is str for k in ("id","body","token")) or type(value["base"]) is not int:
                    raise ValueError()
            except ValueError:
                return self.send_error(400)
            with closing(sqlite3.connect(path)) as db:
                code,result = apply(db,value)
            raw = json.dumps(result).encode()
            self.send_response(code)
            self.send_header("Content-Type","application/json")
            self.send_header("Content-Length",str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

    with ThreadingHTTPServer(("127.0.0.1",0),Handler) as server:
        thread = Thread(target=server.serve_forever,daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}/notes"
        finally:
            server.shutdown()
            thread.join()


def enqueue(path, token, base, text):
    with closing(open_db(path)) as db, db:
        change = dict(id="note",token=token,base=base,body=text)
        db.execute("INSERT INTO queue(payload) VALUES(?)",(json.dumps(change),))


def flush(path, url, lose_reply=False):
    with closing(open_db(path)) as db:
        item = db.execute("SELECT seq,payload FROM queue ORDER BY seq LIMIT 1").fetchone()
        if not item:
            return "empty"
        request = Request(url,data=item[1].encode(),headers={"Content-Type":"application/json"})
        try:
            with urlopen(request,timeout=5) as response:
                note = json.load(response)
        except HTTPError as exc:
            with exc:
                if exc.code==409:
                    return json.load(exc)["code"]
                raise
        if lose_reply:
            return "interrupted"
        with db:
            db.execute("INSERT OR REPLACE INTO notes VALUES(:id,:rev,:body)",note)
            db.execute("DELETE FROM queue WHERE seq=?",(item[0],))
        return "applied"


def drill():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        first,second,server = (root/name for name in ("first.db","second.db","server.db"))
        enqueue(first,"a-1",0,"A")
        enqueue(second,"b-1",0,"B")
        with endpoint(server) as url:
            interrupted = flush(first,url,True)
        profile = root/"restored"
        copy = restore_copy(first,profile)
        with endpoint(server) as url:
            replay = flush(profile/"profile.sqlite",url)
            conflict = flush(second,url)
        with closing(open_db(server)) as db:
            rev = db.execute("SELECT rev FROM notes WHERE id='note'").fetchone()[0]
            count = db.execute("SELECT count(*) FROM receipts").fetchone()[0]
        with closing(open_db(second)) as db:
            pending = db.execute("SELECT count(*) FROM queue").fetchone()[0]
        return dict(first=interrupted,integrity=copy["integrity"],replay=replay,
                    second=conflict,revision=rev,receipts=count,pending=pending)


if __name__=="__main__":
    print(json.dumps(drill(),indent=2))
