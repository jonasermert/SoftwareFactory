from test_phase52 import Fixture
from scripts.extensions.common import digest
from scripts.ops_core import Records
from scripts.desktop_checkouts import git


class Threads(Fixture):
    def setUp(self):
        super().setUp()
        self.file=self.repo/"sample.dart"
        self.file.write_text("int a=1;\nint b=2;\n")
        self.git("add","sample.dart")
        self.commit()
        self.export()
        self.ops("new","",dict(Order=str(self.task),Baseline=git(self.repo,"rev-parse","HEAD^"),
                 Path="sample.dart",Page="head",From="1",Until="1",Type="Required",Text="Check"),"p88")

    def thread(self):
        with self.store.access.transaction() as db:
            return Records(db,"softwarefactory").all("thread")[0]

    def answer(self,row,action,status=200):
        return self.ops("reply",row["id"],dict(token=digest(row),Action=action,Text="Review"),"p88",status)

    def test_revision_and_decision(self):
        old=self.thread()
        self.answer(old,"Answer")
        self.answer(old,"Resolve",400)
        self.answer(self.thread(),"Resolve")
        self.assertTrue(self.thread()["done"])
        self.answer(self.thread(),"Reopen")
        self.assertFalse(self.thread()["done"])
        self.answer(self.thread(),"Resolve")
        self.reviewer()
        self.vote(self.center()[0])
        with self.store.access.transaction() as db:
            decision=Records(db,"softwarefactory").all("threadDecision")[0]
        self.assertIn(old["id"],decision["threads"])
        self.assertEqual(old["head"],decision["head"])

    def test_moved_deleted_duplicated(self):
        for text in ("int b=2;\nint a=1;\n","int b=2;\n","int a=1;\nint a=1;\n"):
            self.file.write_text(text)
            self.git("add","sample.dart")
            self.commit()
            self.assertIn("Stale",str(self.ops(page="p88")))
            self.answer(self.thread(),"Answer",400)

    def test_revoke(self):
        self.reviewer()
        self.assertIn("Check",str(self.ops(page="p88")))
        with self.store.access.transaction() as db:
            db.execute("UPDATE accounts SET projects='[]' WHERE name='reviewer'")
        self.ops(page="p88",status=403)
