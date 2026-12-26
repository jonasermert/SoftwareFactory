import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from scripts.dashboard import Store
from scripts.desktop import session
from scripts.desktop_checkouts import Checkouts, inspect, launch, Problem


class LocalCheckouts(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name).resolve()
        self.store = Store(self.base / "profile", self.base / "reports")
        self.action = Checkouts(self.store)
        self.root = self.base / "My projects" / "Copy"
        self.root.mkdir(parents=True)
        self.git("init", "-b", "feature/start")
        self.git("remote", "add", "origin", "git@github.com:sample_apps/demonested.git")
        (self.root / "app").mkdir()
        self.spec = self.root / "app/pubspec.yaml"
        self.spec.write_text("name: demonested\ndependencies:\n  flutter: {sdk: flutter}\n")
        self.git("add", "app")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-m", "init")

    def git(self, *args):
        subprocess.run(["git", "-C", str(self.root), *args], capture_output=True, check=True)

    def call(self, action, **args):
        result = self.action.handle(dict(action=action, **args), 1)
        if result["running"]:
            self.action.thread.join(10)
            result = self.action.handle({"action":"status"}, 1)
        self.assertFalse(result["running"])
        return result

    def test_discovery_branch_status_and_nested_target(self):
        before = (self.root / ".git/index").stat().st_mtime_ns
        result = self.call("scan", path=str(self.base))
        self.assertFalse(result["links"])
        row, = result["rows"]
        self.assertEqual(row["key"], "demonested")
        self.assertEqual(row["branch"], "feature/start")
        self.assertEqual(row["directory"], str(self.root / "app"))
        self.assertEqual(row["changes"], 0)
        self.assertEqual((self.root / ".git/index").stat().st_mtime_ns, before)
        self.git("switch", "--detach")
        self.spec.write_text(self.spec.read_text() + "# still open\n")
        (self.root / "new.txt").touch()
        row = inspect(self.root, self.store.projects)
        self.assertEqual(row["changes"], 2)
        self.assertTrue(row["branch"].startswith("HEAD · "))

    def test_persistence_editor_and_unlink(self):
        self.call("link", key="demonested", path=str(self.root))
        self.action = Checkouts(self.store)
        row, = self.call("refresh")["rows"]
        self.assertEqual(row["key"], "demonested")
        with patch("scripts.desktop_checkouts.launch") as start:
            self.call("open", key="demonested", editor="Cursor.exe")
            start.assert_called_once_with("Cursor.exe", self.root / "app")
        self.assertFalse(self.call("unlink", key="demonested")["links"])
        self.assertTrue(self.spec.is_file())

    def test_new_remote_rejected_on_every_open(self):
        self.call("link", key="demonested", path=str(self.root))
        self.git("remote","set-url","origin","https://secret@github.com/someone/demonested")
        result = self.call("refresh")
        self.assertEqual(result["rows"][0]["error"], "origin")
        self.assertNotIn("secret", json.dumps(result))
        with patch("scripts.desktop_checkouts.launch") as start, self.assertRaisesRegex(Problem, "origin"):
            self.call("open", key="demonested", editor="idea64.exe")
        start.assert_not_called()

    def test_mismatch_and_missing_manifest(self):
        self.git("remote","set-url","origin","https://github.com/sample_apps/demonested")
        with self.assertRaisesRegex(Problem, "origin"):
            self.call("link", key="demomeals", path=str(self.root))
        self.spec.write_text("name: other\ndependencies:\n  flutter: {sdk: flutter}")
        with self.assertRaisesRegex(Problem, "manifest"):
            self.call("link", key="demonested", path=str(self.root))
        self.spec.unlink()
        self.assertEqual(self.call("scan", path=str(self.root))["rows"][0]["error"], "manifest")

    def test_missing_folder_keeps_link(self):
        self.call("link", key="demonested", path=str(self.root))
        self.root.rename(self.base / "moved")
        result = self.call("refresh")
        self.assertIn("demonested", result["links"])
        self.assertEqual(result["rows"][0]["error"], "missing")

    def test_editor_allowlist_and_separate_arguments(self):
        with self.assertRaisesRegex(Problem, "editor"):
            launch("cmd.exe", self.root)
        with patch.dict("os.environ", {"PATH":str(self.base)}), patch("subprocess.Popen") as popen:
            (self.base / "Cursor.exe").touch()
            launch("Cursor.exe", self.root)
            self.assertEqual(popen.call_args.args[0], [str(self.base / "Cursor.exe"), str(self.root)])

    def test_no_external_clean_command(self):
        self.git("config", "filter.demo.clean", "touch ran")
        (self.root / ".gitattributes").write_text("*.yaml filter=demo\n")
        self.spec.write_text(self.spec.read_text() + "# dirty\n")
        inspect(self.root, self.store.projects)
        self.assertFalse((self.root / "ran").exists())

    def test_admin_only(self):
        desktop = session(self.store)
        self.assertEqual(desktop.dispatch("checkouts", '{}')["status"], 401)
        self.store.access.bootstrap("admin", "locally-tested-pass")
        with self.store.access.transaction() as db:
            self.store.access.save_user(db, dict(name="tester", password="locally-tested-pass",
                role="viewer", projects=[], enabled=True),True)
        desktop.dispatch("login", '{"name":"tester","password":"locally-tested-pass"}')
        self.assertEqual(desktop.dispatch("checkouts", '{"action":"refresh"}')["status"], 403)
