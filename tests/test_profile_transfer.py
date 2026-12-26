import tempfile,unittest
from pathlib import Path
from scripts.dashboard import Store
from scripts.extensions.p094 import snapshot,rehearsal,TABLES


class Transfer(unittest.TestCase):
    def test_two_independent_installations(self):
        with tempfile.TemporaryDirectory() as tmp:
            base=Path(tmp)
            store=Store(base/"source",base/"runs")
            store.access.bootstrap("origin","Test-Probe-992!pass")
            with store.access.transaction() as db:
                db.execute("INSERT INTO tasks(project,title) VALUES('softwarefactory','Probe')")
                db.execute("INSERT INTO sessions(name,hash,created,expires) VALUES('origin','private',1,2)")
                db.execute("INSERT INTO operations VALUES('softwarefactory','slo','api','{}')")
                db.execute("INSERT INTO operations VALUES('softwarefactory','pair','machine','{}')")
                data=snapshot(db,TABLES)
            target=base/"transfer"
            target.mkdir()
            rehearsal(data,target)
            new=Store(target/"profile",base/"new-runs")
            with new.access.transaction() as db:
                self.assertEqual(db.execute("SELECT title FROM tasks").fetchone()[0],"Probe")
                self.assertEqual([r[0] for r in db.execute("SELECT kind FROM operations")],["slo"])
                for table in ("sessions","accounts","order_decisions"):
                    self.assertEqual(db.execute("SELECT count(*) FROM "+table).fetchone()[0],0)
