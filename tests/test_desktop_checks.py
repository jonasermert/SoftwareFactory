import sys
import sqlite3
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest
from unittest.mock import patch

from scripts.dashboard import Store
from scripts.desktop import session
from scripts.desktop_checkouts import Checkouts
from scripts.desktop_checks import Checks, LIMIT, console, flutter, spawn
from scripts.github_api import Problem


class FlutterChecks(unittest.TestCase):
    def prepare_sdk(self):
        subprocess.run([flutter(), "--suppress-analytics", "pub", "get", "--offline"],
                       cwd=self.app, check=True, timeout=100)

    @unittest.skipUnless(os.getenv("FACTORY_FLUTTER_TEST") == "1", "requires Flutter SDK")
    def test_worker_launch(self):
        # Exercise the actual process boundary outside the dashboard's error mapping.
        process, stop = spawn("packageGetOffline", str(self.app))
        try:
            if process.stdin is not None and process.stdin.closed:
                process.stdin = None
            output, _ = process.communicate(timeout=120)
            self.assertEqual(process.returncode, 0, console(output.decode(errors="replace"))[-800:])
            self.assertTrue((self.app / ".dart_tool/package_config.json").is_file())
        finally:
            stop()
            process.wait(timeout=10)

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name).resolve()
        self.store = Store(base / "profile", base / "reports")
        self.root = base / "Test Repo"
        self.app = self.root / "app"
        (self.app / "test").mkdir(parents=True)
        self.test_file = self.app / "test/demo_test.dart"
        (self.app / "pubspec.yaml").write_text("""name: demonested
environment:
  sdk: ^3.5.0
dependencies:
  flutter: {sdk: flutter}
dev_dependencies:
  flutter_test: {sdk: flutter}
""")
        self.test_file.write_text("import 'package:flutter_test/flutter_test.dart';\n"
                                  "void main() {test('addition', () => expect(1 + 1, 2));}\n")
        self.git("init", "-b", "main")
        self.git("remote", "add", "origin", "https://github.com/sample_apps/demonested.git")
        self.git("add", "app")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-m", "init")
        self.links = Checkouts(self.store)
        self.links.save({"demonested":str(self.root)})
        self.checks = Checks(self.links)
        self.addCleanup(self.checks.close)

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.root), *args], text=True).strip()

    def call(self, action="status", key="demonested", **kwargs):
        return self.checks.handle(dict(key=key, action=action, directory=str(self.app), **kwargs))

    def coverage_run(self, content=None, code=0):
        report = self.app / "coverage/lcov.info"

        def run_sdk(mode, directory):
            self.assertEqual(mode, "coverage")
            if content is not None:
                report.parent.mkdir(exist_ok=True)
                report.write_text(content)
            process = subprocess.Popen(
                [sys.executable, "-c", f"raise SystemExit({code})"],
                cwd=directory, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            )
            return process, process.kill

        with patch("scripts.desktop_checks.flutter"), patch(
            "scripts.desktop_checks.spawn", side_effect=run_sdk
        ):
            launched = self.call("start", mode="coverage")["launched"]
            self.checks.thread.join(10)
            result = self.call()
        self.assertIsNone(result["active"])
        item = result["history"][0]
        self.assertEqual(item["id"], launched)
        self.assertEqual(item["code"], code)
        return item, result["output"]

    def test_coverage_requires_new_valid_evidence(self):
        for case in ("missing", "stale", "malformed"):
            with self.subTest(case=case):
                if case == "stale":
                    folder = self.app / "coverage"
                    folder.mkdir()
                    (folder / "lcov.info").write_text("SF:a.dart\nDA:1,1\nend_of_record\n")
                item, output = self.coverage_run("DA:1,1\n" if case == "malformed" else None)
                self.assertEqual(item["status"], "error")
                self.assertNotIn("coverage", item)
                self.assertIn("No new valid LCOV measurement", output)

    def test_inconsistent_totals_never_enter_coverage_history(self):
        item, output = self.coverage_run("SF:a.dart\nDA:1,1\nLF:2\nLH:1\nend_of_record\n")
        self.assertEqual(item["status"], "error")
        self.assertNotIn("coverage", item)
        self.assertIn("No new valid LCOV measurement", output)

    def test_coverage_distinguishes_report_from_process_failure(self):
        data = "SF:a.dart\nDA:1,1\nDA:2,0\nend_of_record\n"
        item, _ = self.coverage_run(data)
        self.assertEqual(item["status"], "passed")
        self.assertEqual(item["coverage"]["percent"], 50)
        failed, _ = self.coverage_run(data, code=1)
        self.assertEqual(failed["status"], "failed")
        self.assertNotIn("coverage", failed)

    # Factory Bench
    def test_bench_series_requires_same_clean_checkout_and_unique_predecessor(self):
        def finish(record):
            self.checks.save(dict(record, status="failed"))
            self.checks.active = None

        def measure(**args):
            result = self.call("start", mode="test", bench=dict(count=3, **args))
            self.checks.thread.join(5)
            row = self.call()["history"][0]
            self.assertEqual(row["id"], result["launched"])
            return row

        with patch("scripts.desktop_checks.flutter"), patch.object(self.checks, "run", finish):
            first = measure()
            second = measure(previous=first["id"])
            self.assertEqual(second["series"], first["series"])
            self.assertEqual(second["attempt"], 2)
            with self.assertRaisesRegex(Problem, "invalid"):
                measure(previous=first["id"])
            third = measure(previous=second["id"])
            with self.assertRaisesRegex(Problem, "invalid"):
                measure(previous=third["id"])
            with self.assertRaisesRegex(Problem, "invalid"):
                self.call("start", mode="test", bench={"count": 100})
            self.test_file.write_text("changed")
            with self.assertRaisesRegex(Problem, "dirty"):
                measure()
            self.git("restore", "app")
            measure_id = measure()["id"]
            self.git("switch", "-c", "different")
            with self.assertRaisesRegex(Problem, "changed"):
                measure(previous=measure_id)

    @unittest.skipUnless(os.getenv("FACTORY_FLUTTER_TEST") == "1", "requires Flutter SDK")
    def test_real_bench(self):
        self.prepare_sdk()
        (self.app / ".gitignore").write_text(".dart_tool/\nbuild/\n")
        self.git("add", "app")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-m", "setup")
        options = {"count": 3}
        for attempt in range(1, 4):
            launched = self.call("start", mode="test", bench=options)["launched"]
            self.checks.thread.join(120)
            row = self.call()["history"][0]
            self.assertEqual((row["id"], row["attempt"], row["status"]), (launched, attempt, "passed"))
            options["previous"] = launched

    @unittest.skipUnless(os.getenv("FACTORY_FLUTTER_TEST") == "1", "requires Flutter SDK")
    def test_scheduled_flutter_series(self):
        self.prepare_sdk()
        (self.app / ".gitignore").write_text(".dart_tool/\nbuild/\n")
        self.git("add", "app")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-m", "setup")
        desktop = session(self.store)
        self.addCleanup(desktop.close)
        monitor = self.store.overview.monitor
        admin = {"role": "admin"}
        args = dict(key="demonested", directory=str(self.app), branch="main",
                    mode="test", count=3, minimum=100, maximum=0, minutes=60)
        plan = monitor.handle(dict(args, action="benchEnable"), admin)["plan"]
        monitor.tick(plan["due"])
        result = monitor.handle(dict(args, action="benchStatus"), admin)
        self.assertIsNone(result["plan"]["issue"])
        self.assertEqual(result["history"][0]["passed"], 3)
        self.assertEqual(result["history"][0]["warning"], "")

    def test_explicit_mode_and_verified_target(self):
        with patch("scripts.desktop_checks.spawn") as spawn:
            with self.assertRaisesRegex(Problem, "invalid"):
                self.call("start", mode="test && cmd")
            with self.assertRaisesRegex(Problem, "changed"):
                self.checks.start("demonested", "test", str(self.root))
            self.git("remote", "set-url", "origin", "https://github.com/other/example")
            with self.assertRaisesRegex(Problem, "origin"):
                self.call("start", mode="test")
            spawn.assert_not_called()

    def test_storage_and_isolation(self):
        for i in range(52):
            self.checks.save(dict(key="demonested", id=str(i), output=f"log {i}", commit="a"*40))
        history, output = Checks(self.links).history("demonested", "2")
        self.assertEqual(len(history), 50)
        self.assertEqual(history[0]["id"], "51")
        self.assertEqual(output, "log 2")
        self.assertEqual(self.call(key="demobooks", selected="2")["history"], [])
        self.assertIsNone(self.call(key="demobooks", selected="2")["output"])

    def test_second_project_uses_its_own_worktree(self):
        other = self.root.parent / "Library"
        other.mkdir()
        subprocess.run(["git", "init", "-q", str(other)], check=True)
        subprocess.run(["git", "-C", str(other), "remote", "add", "origin",
                        "git@github.com:sample_apps/demobooks.git"], check=True)
        (other / "pubspec.yaml").write_text("name: demobooks\ndependencies:\n  flutter: {sdk: flutter}\n")
        self.links.save({"demonested":str(self.root), "demobooks":str(other)})
        with patch("scripts.desktop_checks.flutter"), patch("scripts.desktop_checks.spawn", side_effect=OSError()) as spawn:
            for key, path in (("demobooks", other), ("demonested", self.app)):
                self.checks.start(key, "analyze", str(path))
                self.checks.thread.join(3)
                spawn.assert_called_with("analyze", str(path))
                row, = self.call(key=key)["history"]
                self.assertEqual(row["key"], key)
                self.assertEqual(row["status"], "error")

    def test_storage_error_preserves_result_for_this_project_only(self):
        with patch("scripts.desktop_checks.flutter"), patch("scripts.desktop_checks.spawn", side_effect=OSError()), \
                patch.object(self.checks, "connect", side_effect=sqlite3.OperationalError()):
            self.call("start", mode="test")
            self.checks.thread.join(3)
            self.assertEqual(self.call()["unsaved"]["status"], "error")
            self.assertIsNone(self.call(key="demobooks")["unsaved"])

    def test_console(self):
        self.assertEqual(console("\x1b[31mError\x1b[0m\r\nTOKEN=demo\nBearer ABC"), "Error\nTOKEN=***\nBearer ***")

    def test_sdk_missing(self):
        with patch("scripts.desktop_checks.flutter", side_effect=Problem("sdk")):
            with self.assertRaisesRegex(Problem, "sdk"):
                self.call("start", mode="analyze")

    def test_admin_only(self):
        desktop = session(self.store)
        payload = json.dumps(dict(action="start", key="demonested", mode="test", directory=str(self.app)))
        self.assertEqual(desktop.dispatch("checks", payload)["status"], 401)
        self.store.access.bootstrap("admin", "locally-tested-pass")
        with self.store.access.transaction() as db:
            self.store.access.save_user(db, dict(name="tester", password="locally-tested-pass",
                role="viewer", projects=[], enabled=True),True)
        desktop.dispatch("login", '{"name":"tester","password":"locally-tested-pass"}')
        self.assertEqual(desktop.dispatch("checks", payload)["status"], 403)

    @unittest.skipUnless(os.getenv("FACTORY_FLUTTER_TEST") == "1", "requires Flutter SDK")
    def test_real_flutter(self):
        self.prepare_sdk()
        for mode, expected in (("analyze", "passed"), ("test", "passed"), ("test", "failed"), ("test", "cancelled")):
            if expected == "failed":
                self.test_file.write_text(self.test_file.read_text().replace(", 2)", ", 3)"))
            if expected == "cancelled":
                self.test_file.write_text("""import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main() {test('slow', () async {
  print('x' * 26000);
  print('READY_FOR_CANCEL');
  await Future.delayed(const Duration(seconds: 4));
  File('survived').writeAsStringSync('bad');
});}
""")
            self.call("start", mode=mode)
            if expected == "cancelled":
                with self.assertRaisesRegex(Problem, "busy"):
                    self.call("start", mode="analyze")
                deadline = time.monotonic()+80
                while time.monotonic() < deadline:
                    current = self.call()["active"]
                    self.assertIsNotNone(current)
                    if "READY_FOR_CANCEL" in current["output"]:
                        self.call("cancel", id=current["id"])
                        break
                    time.sleep(.15)
            self.checks.thread.join(120)
            result = self.call()
            self.assertIsNone(result["active"])
            item = result["history"][0]
            print(mode, item["status"], item["seconds"], flush=True)
            self.assertEqual(item["status"], expected, result["output"][-1000:])
            self.assertEqual(item["commit"], self.git("rev-parse", "HEAD"))
            self.assertGreater(item["seconds"], 0)
            if expected == "failed":
                self.assertIn("Expected:", result["output"])
                report = result["diagnosis"]
                self.assertEqual(report["baseline"]["id"], result["history"][1]["id"])
                self.assertEqual(report["findings"][0]["target"]["name"], "addition", result["output"])
                self.test_file.write_text(self.test_file.read_text().replace(", 3)", ", 2)").replace(
                    ";}", ";test('addition extra', () => expect(1, 0));}"))
                self.call("rerun", selected=item["id"], index=0)
                self.checks.thread.join(120)
                rerun = self.call()
                self.assertEqual(rerun["history"][0]["status"], "passed", rerun["output"])
                self.assertEqual(rerun["history"][0]["rerunOf"], item["id"])
                self.assertIn("+1: All tests passed", rerun["output"])
            if expected == "cancelled":
                self.assertTrue(item["truncated"])
                self.assertLessEqual(len(result["output"]), LIMIT)
                time.sleep(4.2)
                self.assertFalse((self.app / "survived").exists())

    def repair_fixture(self):
        from scripts.project_overview import Overview
        host = Overview(self.store, self.links, self.checks, object())
        self.addCleanup(host.monitor.close)
        key = "demonested"
        data = dict(key=key, directory=str(self.app), index=0, point=0, selected="bad")
        row = dict(key=key, directory=str(self.app), mode="test", status="passed",
                   id="ok", branch="main", commit=self.git("rev-parse","HEAD"),
                   seconds=1, changes=0, output="")
        self.checks.save(row)
        self.checks.save(dict(row, status="failed", id="bad", changes=1,
                              output="00:00 +0 -1: addition [E]\n Expected: 2\n test/demo_test.dart 2:8"))
        self.test_file.write_bytes(self.test_file.read_bytes().replace(b", 2)", b", 3)"))
        return host, data

    def test_scoped_repair_and_undo(self):
        from scripts.access import Denied
        host, data = self.repair_fixture()
        def execute(action, **kw):
            return host.execute(dict(data, action=action, **kw), {"role":"admin"})
        with self.assertRaises(Denied):
            host.execute(dict(data, action="repairApply"), {"role":"viewer"})
        before = self.test_file.read_bytes()
        info = execute("repairPreview")
        self.assertIn("expect", info["changes"])
        self.assertEqual(self.test_file.read_bytes(), before)
        token = info["proposals"][0]["token"]
        for invalid in (dict(token="bad"), dict(token=token,point=-1), dict(token=token,selected="other")):
            with self.assertRaises(Problem):
                execute("repairApply", **invalid)
        self.test_file.write_bytes(before+b"// updated")
        with self.assertRaises(Problem):
            execute("repairApply", token=token)
        self.test_file.write_bytes(before)
        with patch("scripts.repairs.flutter"), patch.object(self.checks,"start") as start:
            self.assertTrue(execute("repairApply", token=token, after="arbitrary")["started"])
            start.assert_called_once()
        after = self.test_file.read_bytes()
        self.assertEqual(after, before.replace(b", 3)", b", 2)"))
        undo = execute("status")["undo"]["id"]
        self.test_file.write_bytes(after+b"// preserve")
        with self.assertRaises(Problem):
            execute("repairUndo", token=undo)
        self.test_file.write_bytes(after)
        self.assertTrue(execute("repairUndo", token=undo)["undone"])
        self.assertEqual(self.test_file.read_bytes(), before)
        self.assertIsNone(execute("status")["undo"])

    @unittest.skipUnless(os.getenv("FACTORY_FLUTTER_TEST") == "1", "requires Flutter SDK")
    def test_repair_runs_full_flutter_check(self):
        host, data = self.repair_fixture()
        self.prepare_sdk()
        engine = session(self.store)
        self.addCleanup(engine.close)
        self.store.access.bootstrap("admin", "locally-tested-pass")
        engine.dispatch("login", '{"name":"admin","password":"locally-tested-pass"}')
        def dispatch(action, **kw):
            return engine.dispatch("checks",json.dumps(dict(data,action=action,**kw)))["body"]
        info = dispatch("repairPreview")
        token = info["proposals"][0]["token"]
        self.assertTrue(dispatch("repairApply", token=token)["started"])
        self.store.overview.checks.thread.join(120)
        result = dispatch("status")
        self.assertEqual(result["history"][0]["trigger"], "repair")
        self.assertEqual(result["history"][0]["status"], "passed", result)
        self.assertTrue(dispatch("repairUndo", token=result["undo"]["id"])["undone"])

    def test_analysis_repair_preserves_crlf_and_unrelated_edits(self):
        host, data = self.repair_fixture()
        self.test_file.write_bytes(b"// untouched\r\nnew Widget();\r\n")
        self.checks.save(dict(key="demonested", directory=str(self.app), mode="analyze",
                              id="lint", status="failed", changes=1, seconds=2,
                              output="info • redundant • test/demo_test.dart:2:1 • unnecessary_new"))
        def execute(action, **kw):
            return host.execute(dict(data, selected="lint", action=action, **kw), {"role":"admin"})
        info = execute("repairPreview")
        self.assertIsNone(info["changes"])
        token = info["proposals"][0]["token"]
        with patch("scripts.repairs.flutter"), patch.object(self.checks, "start", side_effect=Problem("sdk")):
            self.assertFalse(execute("repairApply", token=token)["started"])
        self.assertEqual(self.test_file.read_bytes(), b"// untouched\r\nWidget();\r\n")
        with self.assertRaises(Problem):
            execute("repairApply", token=token)

    @unittest.skipUnless(os.getenv("FACTORY_FLUTTER_TEST") == "1", "requires Flutter SDK")
    def test_quality_coverage_real_sdk(self):
        (self.app / "lib").mkdir()
        (self.app / "lib/add.dart").write_text("int add(int a, int b) => a + b;\n")
        self.test_file.write_text("import 'package:flutter_test/flutter_test.dart';\n"
                                  "import 'package:demonested/add.dart';\n"
                                  "void main() {test('sum', () => expect(add(1, 2), 3));}\n")
        self.prepare_sdk()
        self.call("start", mode="coverage")
        self.checks.thread.join(120)
        result = self.call()
        item = result["history"][0]
        self.assertEqual(item["status"], "passed", result["output"])
        self.assertGreater(item["coverage"]["covered"], 0)
        self.assertEqual(item["coverage"]["percent"], 100)
