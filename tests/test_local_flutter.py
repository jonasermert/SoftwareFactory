from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from scripts.quality import check, profile_plan


class LocalFlutter(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.folder = self.root / "apps/demo"
        (self.folder/"lib").mkdir(parents=True)
        self.spec = self.folder/"pubspec.yaml"
        self.spec.write_text("name: sample\ndependencies:\n  flutter:\n    sdk: flutter\n")

    def test_preview_without_registry_or_git(self):
        (self.folder/"lib/main.dart").touch()
        with patch("scripts.quality.git",side_effect=AssertionError), patch("scripts.quality.project",side_effect=AssertionError):
            data = check(None,self.root,member="apps/demo")
        self.assertEqual(data["project"],"sample")
        self.assertEqual(data["type"],"flutter-app")
        self.assertTrue(all(step["cwd"]=="apps/demo" for step in data["steps"]))
        self.assertEqual(data["steps"][-1]["argv"],["flutter","test","--coverage"])

    def test_package_example(self):
        (self.folder/"example/test").mkdir(parents=True)
        (self.folder/"example/pubspec.yaml").touch()
        result = check(None,self.folder)
        self.assertEqual(result["type"],"flutter-package")
        self.assertEqual(result["steps"][-1]["cwd"],"example")

    def test_invalid(self):
        with self.assertRaises(ValueError):
            check(None,self.root,member="../external")
        self.spec.write_text("name: sample")
        with self.assertRaises(ValueError):
            check(None,self.folder)

    def test_profile_not_name(self):
        item = dict(type="flutter-app",focused_tests=["test/login_test.dart"])
        self.assertEqual(profile_plan("alpha",item),profile_plan("beta",item))
        with self.assertRaises(ValueError):
            profile_plan("alpha",dict(item,focused_tests=["../x_test.dart"]))

    def test_flutter_with_version_constraint(self):
        self.spec.write_text("name: sample\ndependencies:\n  flutter: {sdk: flutter, version: any}\n")
        self.assertEqual(check(None,self.folder)["project"],"sample")

    def test_windows_timeout(self):
        import subprocess
        from scripts.quality import execute
        with patch("scripts.quality.os.name", "nt"), patch("scripts.quality.subprocess.Popen") as popen, \
                patch("scripts.quality.subprocess.run", side_effect=FileNotFoundError):
            child = popen.return_value
            child.wait.side_effect = [subprocess.TimeoutExpired("flutter", 1), -1]
            child.poll.return_value = None
            with self.assertRaises(subprocess.TimeoutExpired):
                execute(["flutter", "test"], self.folder, 1)
            child.kill.assert_called_once()
