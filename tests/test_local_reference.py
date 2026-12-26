import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from scripts.reference_projects import local_app
from scripts.access import Denied


class LocalReference(unittest.TestCase):
    def test_unregistered_checkout(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            def git(*args):
                subprocess.run(["git", "-C", folder, "-c", "user.name=Test",
                    "-c", "user.email=t@example.invalid", *args], check=True)
            git("init", "-q")
            member = root / "apps/mobile/pubspec.yaml"
            member.parent.mkdir(parents=True)
            member.write_text("name: sample\ndependencies:\n  flutter: {sdk: flutter}\n")
            (root/"pubspec.yaml").write_text("name: plain_dart")
            git("add", ".")
            git("commit", "-qm", "test")
            member.write_text("name: uncommitted")
            result = json.loads(subprocess.check_output([sys.executable, "-m",
                "scripts.reference_projects", "--app", folder, "--member", "apps/mobile"]))
            self.assertEqual(result["package"], "sample")
            self.assertIsNone(result["release"])
            self.assertNotIn("owner", result)
            with self.assertRaises(ValueError):
                local_app(root)
            with self.assertRaises(Denied):
                local_app(root, "absent")
            for path in ("../app", "/tmp", "a//b", "apps/../mobile"):
                with self.assertRaises(ValueError):
                    local_app(root, path)
