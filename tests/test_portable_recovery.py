from contextlib import closing
from pathlib import Path
import tempfile
import sqlite3
import unittest
from scripts.extensions import p094 as move
from scripts.access import Denied


class Recovery(unittest.TestCase):
    def test_isolation(self):
        with closing(sqlite3.connect(":memory:")) as db:
            db.executescript("CREATE TABLE board_views(name TEXT); INSERT INTO board_views VALUES('private');"
                             "CREATE TABLE accounts(secret TEXT); INSERT INTO accounts VALUES('secret');")
            data=move.snapshot(db,move.TABLES)
            self.assertFalse(db.in_transaction)
            self.assertEqual(data,{})
            db.execute("BEGIN")
            move.snapshot(db,move.TABLES)
            self.assertTrue(db.in_transaction)

    def test_counts(self):
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder)
            data={"tasks":[dict(id=1,project="app",title="demo",state="todo",revision=1,details="{}")]}
            report=move.rehearsal(data,root)
            self.assertEqual(report["countDifferences"],{"tasks":0})
            self.assertGreaterEqual(report["restoreMs"],0)
            report["entries"][0]["count"]=2
            with self.assertRaises(Denied):
                move.verify(root,report,data)

    def test_no_private_json(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaises(Denied):
                move.rehearsal({"board_views":[{"private":"data"}]},Path(folder))
            self.assertEqual(list(Path(folder).iterdir()),[])
