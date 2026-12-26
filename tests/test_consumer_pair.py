from pathlib import Path
import tempfile
import subprocess
import unittest
from unittest.mock import patch
import yaml
from scripts.extensions import p083 as m
from scripts.desktop_checkouts import git


class Consumers(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root=Path(temp.name).resolve()
        self.projects={}
        for name in ("alpha","beta","shared"):
            root=self.root/name
            root.mkdir()
            repo="sample_apps/"+name
            self.projects[name]=dict(name=name,repository=repo)
            git(root,"init","-q")
            git(root,"remote","add","origin","https://github.com/"+repo+".git")
            (root/"pubspec.yaml").write_text("name: "+name)
            (root/"pubspec.lock").write_text("packages: {}")
            (root/"test").mkdir()
            (root/"test/card_test.dart").write_text("void main() {}")
            git(root,"add",".")
            git(root,"-c","user.name=t","-c","user.email=t@example.invalid","commit","-qm","fixture")

    def compare(self,name,run):
        roots=dict(consumer=self.root/name,provider=self.root/"shared")
        plan=dict(consumer=name,provider="shared",widgetTests=["test/card_test.dart"],
                  consumerHead=git(roots["consumer"],"rev-parse","HEAD"),
                  providerHead=git(roots["provider"],"rev-parse","HEAD"))
        with patch.object(m,"project",side_effect=self.projects.__getitem__):
            return m.trial(plan,roots,"flutter",run)

    def test_two_apps_and_abort(self):
        def run(args,cwd,**kw):
            bad=False
            if args[1]=="test":
                self.assertEqual(args[2:],["test/card_test.dart"])
                override=cwd/"pubspec_overrides.yaml"
                if override.exists():
                    path=Path(yaml.safe_load(override.read_text())["dependency_overrides"]["shared"]["path"])
                    self.assertNotEqual(path,self.root/"shared")
                    self.assertTrue(path.is_dir())
                    bad="beta" in (cwd/"pubspec.yaml").read_text()
            return subprocess.CompletedProcess(args,int(bad))
        for name,expected in [("alpha","Stable"),("beta","Regression")]:
            result=self.compare(name,run)
            self.assertEqual(m.verdict(result["base"],result["candidate"]),expected)
        def abort(args,cwd,**kw):
            (cwd/"pubspec.lock").write_text("edited")
            raise KeyboardInterrupt()
        with self.assertRaises(KeyboardInterrupt):
            self.compare("alpha",abort)
        for root in self.root.iterdir():
            self.assertEqual(git(root,"status","--porcelain"),"")
