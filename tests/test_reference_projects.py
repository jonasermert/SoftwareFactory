import json
from pathlib import Path
import subprocess
import tempfile
import unittest

from scripts import reference_projects as pilots
from scripts.github_api import Problem


class ReferenceTests(unittest.TestCase):
    def setUp(self):
        self.plan = {role: dict(owner=f"team-{role}", project=role,
                                dataset="synthetic", fixture="fake")
                     for role in pilots.ROLES}

    def test_complete_plan_and_explicit_approval(self):
        self.assertEqual(pilots.review(self.plan), [])
        self.plan["windows"]["dataset"] = "approved"
        self.assertEqual(pilots.review(self.plan), ["windows.approval missing"])
        self.plan["windows"]["approval"] = "ticket-123"
        self.assertEqual(pilots.review(self.plan), [])

    def test_duplicate_and_invalid_values(self):
        self.plan["package"].update(owner=" TEAM-APP ", project="App",
                                    dataset="production", fixture=" ")
        self.assertEqual(pilots.review(self.plan), [
            "package.project duplicate", "package.owner duplicate",
            "package.dataset unclear", "package.fixture missing"])
        del self.plan["windows"]
        with self.assertRaises(ValueError):
            pilots.review(self.plan)
        with self.assertRaises(ValueError):
            json.loads('{"app":1,"app":2}', object_pairs_hook=pilots.unique_fields)

    def test_registered_app_pin(self):
        row = json.loads(pilots.DEFAULT.read_text(encoding="utf-8"))["app"]
        self.assertEqual(pilots.registry()[row["project"]]["type"], "flutter-app")
        self.assertRegex(row["commit"], r"^[0-9a-f]{40}$")

    def test_pin_dirty_tree_commit_drift_and_wrong_origin(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder).resolve()

            def git(*args):
                return subprocess.check_output(
                    ["git", "-C", folder, "-c", "user.name=Test",
                     "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false",
                     *args], text=True).strip()

            git("init", "-q")
            git("remote", "add", "origin", "https://github.com/sample_apps/demo.git")
            (root / "pubspec.yaml").write_text(
                "name: demo\ndependencies:\n  flutter:\n    sdk: flutter\n", encoding="utf-8")
            git("add", "pubspec.yaml")
            git("commit", "-qm", "first")
            projects = {"app": dict(repository="sample_apps/demo", type="flutter-app", name="demo")}
            row = dict(project="app", commit=git("rev-parse", "HEAD"))

            def blockers():
                return pilots.verify_app(row, root, projects)["blockers"]

            self.assertEqual(blockers(), [])
            extra = root / "extra"
            extra.write_text("changed", encoding="utf-8")
            self.assertEqual(blockers(), ["Local changes"])
            self.assertTrue(extra.exists())
            extra.unlink()
            git("commit", "--allow-empty", "-qm", "second")
            self.assertEqual(blockers(), ["Deviating Commit"])
            self.assertNotEqual(git("rev-parse", "HEAD"), row["commit"])
            git("remote", "set-url", "origin", "https://github.com/sample_apps/other.git")
            with self.assertRaises(Problem):
                blockers()
            row["commit"] = "main"
            with self.assertRaises(ValueError):
                blockers()
