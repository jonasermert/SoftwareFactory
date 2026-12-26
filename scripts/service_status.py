"""Profile-local service probes. Never serialize project data or raw exceptions."""
from contextlib import closing
from datetime import datetime, timedelta, timezone
from http.client import HTTPConnection
import shutil
import sqlite3
from threading import Lock, Thread


class ServiceStatus:
    def __init__(self, store):
        self.store = store
        self.lock = Lock()
        self.last = None
        self.values = {}
        self.port = None

    def checks(self):
        host = self.store.overview
        def api():
            if host.desktop:
                return not host.monitor.stop.is_set()
            if not self.port:
                return None
            with closing(HTTPConnection("127.0.0.1", self.port, timeout=2)) as conn:
                conn.request("GET", "/api/health")
                response = conn.getresponse()
                return response.status == 200 and b'"ok"' in response.read(256)

        def board():
            with closing(sqlite3.connect(self.store.db.resolve().as_uri() + "?mode=ro", uri=True, timeout=1)) as db:
                db.execute("SELECT id FROM tasks LIMIT 1").fetchone()
            return True

        def reports():
            if not self.store.runs.exists():
                return None
            next(self.store.runs.iterdir(), None)
            return True

        def worker():
            if not host.tools or not host.monitor.thread:
                return None
            return host.monitor.thread.is_alive() and not host.monitor.issue

        return {
            "api": api,
            "board": board,
            "catalog": lambda: bool(self.store.projects),
            "reports": reports,
            "flutter": lambda: bool(shutil.which("flutter")) if host.tools else None,
            "scheduler": worker,
        }

    def start(self):
        stop = self.store.overview.monitor.stop

        def sample():
            while not stop.is_set():
                self.read()
                stop.wait(60)
        Thread(target=sample, daemon=True).start()

    def read(self):
        with self.lock:
            now = datetime.now(timezone.utc)
            if self.last is None or (now - self.last).total_seconds() >= 60:
                self.values = {}
                for key, check in self.checks().items():
                    try:
                        self.values[key] = check()
                    except Exception:
                        self.values[key] = False
                self.last = now
            payload = dict(at=self.last.isoformat(timespec="seconds"), components=self.values,
                           history={}, incidents=[], stored=True)
            file = "desktop-status.db" if self.store.overview.desktop else "web-status.db"
            try:
                with closing(sqlite3.connect(self.store.state / file, timeout=1)) as db, db:
                    db.execute("""CREATE TABLE IF NOT EXISTS days(
                        day TEXT, component TEXT, passed INTEGER, total INTEGER, last INTEGER,
                        PRIMARY KEY(day,component))""")
                    db.execute("""CREATE TABLE IF NOT EXISTS incidents(
                        component TEXT, started INTEGER, ended INTEGER, PRIMARY KEY(component,started))""")
                    day = self.last.date().isoformat()
                    minute = int(self.last.timestamp() // 60)
                    for key, ok in self.values.items():
                        if ok is None:
                            continue
                        written = db.execute("""INSERT INTO days VALUES(?,?,?,1,?)
                            ON CONFLICT(day,component) DO UPDATE SET passed=passed+excluded.passed,
                            total=total+1,last=excluded.last WHERE last<excluded.last""",
                            (day, key, ok, minute))
                        if not written.rowcount:
                            continue
                        if ok:
                            db.execute("UPDATE incidents SET ended=? WHERE component=? AND ended IS NULL",
                                       (minute*60, key))
                        else:
                            db.execute("""INSERT INTO incidents SELECT ?,?,NULL WHERE NOT EXISTS(
                                SELECT 1 FROM incidents WHERE component=? AND ended IS NULL)""",
                                (key, minute*60, key))
                    cutoff = (now - timedelta(days=89)).replace(hour=0, minute=0, second=0, microsecond=0)
                    db.execute("DELETE FROM days WHERE day < ?", (cutoff.date().isoformat(),))
                    db.execute("DELETE FROM incidents WHERE ended < ?", (int(cutoff.timestamp()),))
                    for key, day, passed, total in db.execute("SELECT component,day,passed,total FROM days"):
                        if key in self.values:
                            payload["history"].setdefault(key, {})[day] = [passed, total]
                    rows = db.execute("SELECT component,started,ended FROM incidents ORDER BY ended IS NULL DESC, started DESC LIMIT 100")
                    payload["incidents"] = [dict(component=k, start=a, end=b)
                                            for k,a,b in rows if k in self.values]
            except (OSError, sqlite3.Error):
                payload["stored"] = False
            from scripts.extensions.p092 import public
            try:
                with closing(sqlite3.connect(self.store.db.resolve().as_uri()+"?mode=ro",uri=True)) as board:
                    import json
                    rows=board.execute("SELECT body FROM operations WHERE kind='bulletin' ORDER BY rowid DESC LIMIT 50")
                    payload["bulletins"]=[public(json.loads(row[0])) for row in rows]
            except (sqlite3.Error,ValueError,TypeError,KeyError):
                payload["bulletins"]=[]
            return payload
