import os
from pathlib import Path
import tempfile
import unittest
import subprocess

from scripts.extensions.lab.runner import plan, run, artifacts


class Runner(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.repo = self.root/"app"
        self.repo.mkdir()
        (self.repo/"pubspec.yaml").write_text("name: demo")
        def git(*args):
            return subprocess.check_output(["git",*args],cwd=self.repo,text=True).strip()
        git("init","-q")
        git("add",".")
        git("-c","user.name=test","-c","user.email=test@example.invalid","commit","-qm","test")
        self.commit = git("rev-parse","HEAD")
        self.sdk = self.root/"flutter"
        self.sdk.write_text("""#!/bin/sh
if [ "$1" = "--version" ]; then
  echo '{"frameworkVersion":"test","frameworkRevision":"rev","dartSdkVersion":"3"}'
  exit 0
fi
echo "private log"
if [ "$1" = "build" ]; then
  mkdir -p build/web
  touch build/web/index.html build/web/main.dart.js build/web/flutter_bootstrap.js
fi
""")
        self.sdk.chmod(0o700)

    @unittest.skipIf(os.name=="nt","POSIX fixture")
    def test_build(self):
        data = run(self.repo,self.commit,self.sdk,target="web")
        self.assertTrue(data["passed"])
        self.assertFalse((self.repo/"build").exists())
        self.assertNotIn("private log",str(data))
        self.assertEqual(len(data["artifacts"]),3)

    @unittest.skipIf(os.name=="nt","POSIX fixture")
    def test_failed_analysis(self):
        self.sdk.write_text(self.sdk.read_text()+'\n[ "$1" != analyze ]\n')
        data = run(self.repo,self.commit,self.sdk)
        self.assertFalse(data["passed"])
        self.assertEqual(len(data["steps"]),3)

    def test_boundaries(self):
        self.assertRaises(ValueError,plan,"web","--help")
        self.assertRaises(ValueError,run,self.repo,self.commit,self.sdk,"../")
        self.assertRaises(ValueError,artifacts,self.repo,"wasm")
        self.assertEqual(plan("checks","emulator-5554")[-1][-1],"emulator-5554")
