import json
import os
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from scripts import setup_check
from scripts.access import Denied
from scripts.dashboard import Store, handler
from scripts.desktop import session
from scripts.github_api import Problem

ADMIN = {"role": "admin", "name": "private-user", "sid": 99999}


class SetupTest(unittest.TestCase):
    def setUp(self):
        env = patch.dict(os.environ, FACTORY_WEB_TOOLS="", FACTORY_WEB_CHECKOUTS="", FLUTTER_ROOT="", FACTORY_CLI="",
                         FACTORY_GITHUB="", FACTORY_GITHUB_TOKEN_FILE="")
        env.start()
        self.addCleanup(env.stop)
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "private-user"
        self.store = Store(self.root, self.root / "runs")
        self.store.runs.mkdir()
        handler(self.store, self.root, 8765)
        self.host = self.store.overview
        self.addCleanup(self.host.monitor.close)

    def report(self):
        data = self.host.handle({"action":"setupCheck"}, ADMIN)
        encoded = json.dumps(data)
        for word in ("private-user", "99999", "secret-value", str(self.root), "PermissionError"):
            self.assertNotIn(word, encoded)
        self.assertEqual(data["host"], "server")
        self.assertTrue(all(c["next"] for c in data["checks"]))
        return {entry["id"]:entry["state"] for entry in data["checks"]}

    def test_minimal_server_runs_no_external_tools(self):
        before = set(self.root.iterdir())
        with patch("subprocess.Popen", side_effect=AssertionError), patch(
                "scripts.desktop_checks.flutter", side_effect=AssertionError):
            self.assertEqual(self.report(), {"profile":"ok", "board":"ok", "reports":"ok"})
        self.assertEqual(set(self.root.iterdir()),before)
        self.assertNotIn("setupCheck", json.dumps(self.store.service_status.read()))

    def test_denied_before_any_probe(self):
        with patch.object(setup_check,"writable",side_effect=AssertionError):
            for role in ("viewer", "operator", "developer"):
                with self.assertRaises(Denied):
                    self.host.handle({"action":"setupCheck"}, {"role":role})
        with self.assertRaises(ValueError):
            self.host.handle({"action":"setupCheck", "path":"/tmp"}, ADMIN)

    def test_read_only_profile_isolated_and_retry(self):
        with patch.object(setup_check,"NamedTemporaryFile",side_effect=PermissionError("private-user/secret-value")):
            self.assertEqual(self.report(),{"profile":"blocked","board":"ok","reports":"ok"})
        self.assertEqual(self.report()["profile"],"ok")
        self.assertFalse(any(self.root.glob(".factory-probe-*")))

    @unittest.skipIf(os.name=="nt" or getattr(os,"geteuid",lambda:0)()==0,"requires POSIX user permissions")
    def test_read_only_directory_on_disk(self):
        self.root.chmod(0o500)
        try:
            self.assertEqual(self.report()["profile"],"blocked")
        finally:
            self.root.chmod(0o700)
        self.assertEqual(self.report()["profile"],"ok")

    def test_flutter_missing_and_restored(self):
        self.host.tools=True
        self.host.links.paths["softwarefactory"]=str(self.root)
        def status():
            return self.host.checks.handle({"action":"status","key":"softwarefactory"})
        with patch("scripts.desktop_checks.flutter", side_effect=Problem("sdk")):
            result = self.report()
            self.assertEqual(result["flutter"],"optional")
            self.assertEqual(result["board"],"ok")
            self.assertEqual(status()["startIssue"],"sdk")
            self.assertIn("tasks",self.store.snapshot())
        with patch("scripts.desktop_checks.flutter",return_value="/private-user/flutter"):
            self.assertTrue(all(v=="ok" for k,v in self.report().items() if k != "pubCache"))
            self.assertEqual(self.report()["checkoutWrite"], "ok")
            self.assertIsNone(status()["startIssue"])

    def test_github_access_file_not_read_or_exposed(self):
        self.store.github.targets["softwarefactory"]="private-user/secret-value"
        token=self.root/"secret-value"
        token.write_text("secret-value")
        with patch.dict(os.environ,FACTORY_GITHUB_TOKEN_FILE=str(token)), patch.object(
                Path,"read_text",side_effect=AssertionError):
            self.assertEqual(self.report()["githubFile"],"ok")
            token.unlink()
            self.assertEqual(self.report()["githubFile"],"optional")
        with patch("shutil.which",return_value=None):
            self.assertEqual(self.report()["gh"],"optional")

    def test_desktop_auth_and_specific_checks(self):
        app=session(self.store)
        self.addCleanup(app.close)
        body=json.dumps({"action":"setupCheck"})
        self.assertEqual(app.dispatch("overview",body)["status"],401)
        self.assertEqual(app.dispatch("setup", json.dumps({
            "name":"admin","password":"test-only-password"}))["status"],200)
        data=app.dispatch("overview",body)["body"]
        self.assertEqual(data["host"],"windows")
        self.assertNotIn("admin",json.dumps(data))
        self.assertNotIn("private-user",json.dumps(data))
        self.assertEqual({c["id"] for c in data["checks"]},
                         {"profile","board","reports","backup","checkout","git","flutter","pubCache"})

    def test_tools_do_not_leak_paths(self):
        import hashlib
        binary = self.root / "private-user.exe"
        binary.write_bytes(b"fixture")
        binary.chmod(0o700)
        self.host.tools = True
        self.host.links.paths["softwarefactory"] = str(self.root)
        digest = hashlib.sha256(binary.read_bytes()).hexdigest()
        with patch.dict(os.environ, FACTORY_CLI=str(binary), FACTORY_CLI_SHA256=digest,
                        PUB_CACHE=str(self.root), FLUTTER_ROOT=str(self.root / "sdk")), patch(
                "scripts.desktop_checks.flutter", return_value=str(self.root / "bin/flutter")):
            report = self.report()
            self.assertEqual(report["cliBinary"], "ok")
            self.assertEqual(report["sdkMatch"], "optional")
            self.assertEqual(report["pubCache"], "optional")
            binary.write_bytes(b"changed")
            self.assertIsNone(setup_check.project_terminal.executable())
            (self.root / "hosted").mkdir()
            (self.root / "hosted/package").write_bytes(b"1234")
            self.assertEqual(setup_check.setup_tools.cache_size(self.root / "hosted"), (4, True))
            self.assertEqual(setup_check.setup_tools.cache_size(self.root / "hosted", 0), (0, False))
            for folder in (self.root, self.root / "sdk"):
                meta = folder / "bin/cache/flutter.version.json"
                meta.parent.mkdir(parents=True)
                meta.write_text('{"frameworkVersion":"3.44.0"}')
            self.assertEqual(self.report()["sdkMatch"], "ok")
            meta.write_text('{"frameworkVersion":"3.41.0"}')
            self.assertEqual(self.report()["sdkMatch"], "optional")
            self.assertEqual(self.report()["pubCache"], "ok")
            self.assertEqual(self.report()["cliBinary"], "optional")
