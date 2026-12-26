from contextlib import closing
from pathlib import Path
import sqlite3
import tempfile
import unittest
from scripts.extensions.lab import b271 as lab
from scripts.schema_snapshot import snapshot,digest


class Migration(unittest.TestCase):
    def test_index_invalidates_proof(self):
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/"old.db"
            with closing(sqlite3.connect(path)) as db:
                db.executescript("CREATE TABLE notes(title TEXT UNIQUE); INSERT INTO notes VALUES('private row');")
                before=snapshot(path)
                db.execute("CREATE INDEX extra ON notes(title)")
                after=snapshot(path)
            self.assertNotIn("private row",str(after))
            self.assertEqual(lab.schema(before,after)["added"],["index:extra"])
            checks=[dict(platform="web",fixture="a"*64,source=0,schema=digest(before),ms=1,data=True,rollback=True)]
            def valid(schema):
                return lab.proof(schema,"a"*64,["web"],checks)["platforms"]["web"]["passed"]
            self.assertTrue(valid(before))
            self.assertFalse(valid(after))
            checks[0]["rollback"]=False
            self.assertFalse(valid(before))

    def test_boundaries(self):
        seed=dict(schema="notes-v1",value=10)
        data=lab.fixtures(seed,3,7)
        self.assertEqual(data,lab.fixtures(seed,3,7))
        self.assertEqual(data["foreignKeyErrors"],[])
        self.assertEqual([len(s or "") for _,_,s in data["rows"][:3]],[0,64,0])

    def test_old_versions(self):
        for version in (1,2):
            with closing(sqlite3.connect(":memory:")) as old, closing(sqlite3.connect(":memory:")) as new:
                lab.fixture(old,5)
                if version==2:
                    old.executescript("ALTER TABLE notes ADD COLUMN synced INTEGER DEFAULT 0; UPDATE version SET n=2;")
                old.backup(new)
                lab.migrate(new,version)
                self.assertEqual(old.execute("SELECT n FROM version").fetchone(),(version,))
                self.assertEqual(new.execute("SELECT count(*) FROM notes WHERE synced=0").fetchone(),(5,))
                self.assertEqual(new.execute("SELECT n FROM version").fetchone(),(3,))
