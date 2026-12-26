"""Two local consumers and real Git checkouts with a controlled test runner."""
import subprocess
import tempfile
import unittest
from pathlib import Path
from scripts.extensions.p083 import trial, fingerprints, project, git


class Trial(unittest.TestCase):
    def test_isolation_and_interrupt(self):
        with tempfile.TemporaryDirectory() as tmp:
            def repo(key):
                path=Path(tmp)/key
                path.mkdir()
                (path/"pubspec.yaml").write_text("name: "+project(key)["name"])
                (path/"pubspec.lock").write_text("original")
                for args in (["init","-q"],["remote","add","origin","https://github.com/"+project(key)["repository"]],
                             ["add","."],["-c","user.name=Trial","-c","user.email=test@example.invalid","commit","-qm","fixture"]):
                    subprocess.run(["git","-C",path,*args],check=True)
                return path
            provider=repo("demobutton")
            for key in ("demoexpenses","demobooks"):
                app=repo(key)
                roots=dict(consumer=app,provider=provider)
                plan=dict(consumer=key,provider="demobutton",consumerHead=git(app,"rev-parse","HEAD"),
                          providerHead=git(provider,"rev-parse","HEAD"))
                original=fingerprints(app)
                interrupt=False
                def tool(cmd,**kwargs):
                    self.assertEqual(cmd[0], "fixture")
                    cwd=kwargs["cwd"]
                    self.assertNotEqual(cwd,app)
                    (cwd/"pubspec.lock").write_text("changed")
                    if interrupt:
                        raise KeyboardInterrupt
                    failed=key=="demoexpenses" and (cwd/"pubspec_overrides.yaml").exists() and cmd[1]=="test"
                    return subprocess.CompletedProcess(cmd,int(failed))
                result = trial(plan, roots, "fixture", runner=tool)
                self.assertEqual(result["base"], "passed")
                self.assertEqual(result["candidate"], "failed" if key == "demoexpenses" else "passed")
                interrupt = True
                self.assertRaises(KeyboardInterrupt, trial, plan, roots, "fixture", runner=tool)
                self.assertEqual(fingerprints(app),original)
