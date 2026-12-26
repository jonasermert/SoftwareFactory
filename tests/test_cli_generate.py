import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts.access import Denied
from scripts.cli_generate import prepare


@patch.dict(os.environ,FACTORY_CLI_WRITE="demo")
class Generation(unittest.TestCase):
    def setUp(self):
        folder=tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root=Path(folder.name).resolve()
        (self.root/"pubspec.yaml").write_text("name: demo")

    def preview(self):
        _,plan=prepare(["generate","model","user"],"demo")
        stage=plan.stage(self.root,"head")
        self.addCleanup(plan.cleanup)
        (stage/"lib").mkdir()
        (stage/"lib/user.dart").write_text("class User {}")
        self.assertIn("class User",plan.collect())
        plan.cleanup()
        self.assertFalse((self.root/"lib").exists())
        return plan

    def test_once(self):
        plan=self.preview()
        self.assertRaises(Denied,plan.apply,self.root,"other","demo")
        plan.apply(self.root,"head","demo")
        self.assertEqual((self.root/"lib/user.dart").read_text(),"class User {}")
        self.assertRaises(Denied,plan.apply,self.root,"head","demo")

    def test_stale_and_conflict(self):
        plan=self.preview()
        (self.root/"pubspec.lock").write_text("new")
        self.assertRaises(Denied,plan.apply,self.root,"head","demo")
        plan=self.preview()
        (self.root/"lib").mkdir()
        target=self.root/"lib/user.dart"
        target.write_text("existing")
        self.assertRaises(Denied,plan.apply,self.root,"head","demo")
        self.assertEqual(target.read_text(),"existing")

    def test_policy(self):
        for name in ("../file","--help","file.dart","A","a/b"):
            self.assertRaises(Denied,prepare,["generate","feature",name],"demo")
        self.assertRaises(Denied,prepare,["generate","model","x"],"other")
        self.assertIsNone(prepare(["generate","model","x","--dry-run"],"other")[1])
