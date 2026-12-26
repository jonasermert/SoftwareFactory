import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
from threading import Thread
import unittest
from unittest.mock import patch

from scripts import platform_report as reports, platform_acceptance as runner
from scripts.access import Denied
from scripts.dashboard import Store, handler, WEB, ThreadingHTTPServer
from scripts.github_api import Problem
from scripts.platform_windows import exercise as desktop
from scripts.desktop_updates import installed
from scripts.verify import REQUIRED_WEB

SHA = "a" * 40


def sample(target="pi-arm64", mode="hardware", commit=SHA):
    return dict(schema=reports.SCHEMA, target=target, mode=mode, commit=commit,
                createdAt="2025-01-01T10:00:00Z", version="2.0.0-rc.10", runtime="27.0.1",
                checks={k: dict(status="passed", ms=12) for k in reports.TARGETS[target]})


class PlatformTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()

    def test_split_commits_architectures_and_emulation(self):
        overview = lambda row: reports.overview(self.root, SHA, row)
        self.assertEqual(len(overview(None)["pending"]), 3)
        overview(sample(commit="b" * 40))
        overview(sample("web-amd64", "vm"))
        overview(sample("windows-amd64", "vm"))
        result = overview(sample(mode="emulated"))
        self.assertEqual(result["pending"], ["pi-arm64"])
        self.assertEqual(len(result["results"]), 4)
        self.assertEqual(overview(sample())["pending"], [])
        self.assertEqual(len(overview(sample())["results"]), 5)
        failed = sample()
        failed["checks"]["persisted"]["status"] = "failed"
        self.assertEqual(overview(failed)["pending"], ["pi-arm64"])
        self.assertEqual(len(reports.overview(self.root, None)["pending"]), 3)

    def test_admin_only_strict_fields(self):
        store = Store(self.root, self.root / "runs")
        handler(store, self.root, 8765)
        self.addCleanup(store.overview.monitor.close)
        request = dict(action="importAcceptance", report=sample())
        with self.assertRaises(Denied):
            store.overview.handle(request, dict(role="viewer"))
        with patch("scripts.acceptance_report.installed", return_value=SHA):
            response = store.overview.handle(request, dict(role="admin"))
            self.assertIsNone(response["report"])
            self.assertTrue(response["platforms"]["results"][0]["accepted"])
            for fields in (dict(version="private"), dict(token="secret"), dict(checks={}),
                           dict(mode="unknown"), dict(commit="bad"), dict(target="windows-amd64")):
                with self.assertRaises(Problem):
                    store.overview.handle(dict(request, report=dict(sample(), **fields)), dict(role="admin"))
            self.assertEqual(len(reports.overview(self.root, SHA)["results"]), 1)

    def test_interrupted_run_and_cleanup(self):
        with patch.object(runner, "ROOT", self.root), patch.object(runner, "checkout", return_value=(SHA, True)), \
                patch.object(runner, "docker", side_effect=["default", "x86_64", "27.0.1",
                                                          RuntimeError("private"), "", "", ""]) as docker:
            (self.root / "VERSION").write_text("2.0.0")
            with self.assertRaises(RuntimeError):
                runner.run("pi-arm64", "emulated")
            body = next(self.root.rglob("*.json")).read_text()
            self.assertNotIn("private", body)
            report = reports.validate(json.loads(body))
            self.assertEqual(report["checks"]["container"]["status"], "failed")
            self.assertEqual(report["checks"]["login"]["status"], "skipped")
            self.assertEqual([x.args[0] for x in docker.call_args_list[-3:]], ["rm", "volume", "image"])

    @unittest.skipUnless((WEB / "version.json").exists(), "requires web build")
    def test_real_loopback_reopen_database(self):
        web = self.root / "web"
        for name in REQUIRED_WEB:
            (web / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(WEB / name, web / name)
        meta = json.loads((web / "version.json").read_text())
        (web / "version.json").write_text(json.dumps(dict(meta, commit=SHA)))
        evidence = runner.Evidence("web-amd64", "vm", SHA, meta["version"], "1.0")
        password = "test-only-password"
        servers = []

        def close():
            if servers:
                server, store, thread = servers.pop()
                server.shutdown()
                server.server_close()
                thread.join()
                store.overview.monitor.close()

        self.addCleanup(close)
        initial = ThreadingHTTPServer(("127.0.0.1", 0), None)
        port = initial.server_port

        def boot():
            restart = bool(servers)
            close()
            server = ThreadingHTTPServer(("127.0.0.1", port), None) if restart else initial
            store = Store(self.root, self.root / "runs")
            if not restart:
                store.access.bootstrap("probe", password)
            server.RequestHandlerClass = handler(store, web, port)
            thread = Thread(target=server.serve_forever, daemon=True)
            servers.append((server, store, thread))
            thread.start()

        runner.exercise(evidence, boot, boot, password, port)
        self.assertEqual(len(evidence.data["checks"]), 8)
        self.assertNotIn(password, json.dumps(evidence.data))

    @unittest.skipUnless(os.getenv("FACTORY_FLUTTER_TEST") == "1", "requires Flutter SDK")
    def test_engine_protocol_with_real_flutter(self):
        from scripts.acceptance_report import installed as commit
        evidence = runner.Evidence("windows-amd64", "vm", commit(), installed(), "1.0")
        evidence.measure("install", lambda: None)
        desktop(evidence, [sys.executable, "-m", "scripts.desktop"], self.root)
        self.assertEqual(len(evidence.data["checks"]), 8)
