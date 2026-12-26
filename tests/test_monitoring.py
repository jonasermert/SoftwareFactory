import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

from scripts.dashboard import Store
from scripts.desktop import session
from scripts.desktop_checks import outdated_packages
from scripts.github_api import Problem
from scripts.monitoring import Monitor


class MonitoringTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name).resolve()
        self.root = base / "demo"
        self.root.mkdir()
        self.git("init", "-b", "main")
        self.git("remote", "add", "origin", "git@github.com:sample_apps/demobooks.git")
        (self.root / "pubspec.yaml").write_text("name: demobooks\ndependencies:\n  flutter: {sdk: flutter}")
        self.git("add", ".")
        self.commit()
        self.store = Store(base/"profile", base/"runs")
        self.desktop = session(self.store)
        self.addCleanup(self.desktop.close)
        self.host = self.store.overview
        self.host.links.save({"demobooks":str(self.root)})
        self.monitor = self.host.monitor
        self.admin = {"role":"admin"}
        self.settings = dict(action="enable", key="demobooks", minutes=15, mode="both",
                             watch=True, branch="main", directory=str(self.root))
        self.calls = []
        def spawn(mode, directory):
            self.calls.append((mode, directory))
            p = subprocess.Popen([sys.executable, "-c", "print('output');exit(1)" if mode=="test" else "print('ok')"],
                                 stdout=subprocess.PIPE)
            return p, p.kill
        for mock in (patch("scripts.desktop_checks.spawn", side_effect=spawn),
                     patch("scripts.desktop_checks.flutter"), patch.object(Monitor,"ensure_worker")):
            mock.start()
            self.addCleanup(mock.stop)

    def git(self, *args):
        return subprocess.check_output(["git","-C",str(self.root),*args],text=True).strip()

    def commit(self):
        self.git("-c","user.name=Demo","-c","user.email=test@example.com","commit","--allow-empty","-m","test")

    def enable(self, **args):
        result = self.monitor.handle({**self.settings, **args}, self.admin)
        return result["rows"][0]["plan"]["due"]

    def test_schedule_is_opt_in_serial_and_persistent(self):
        self.monitor.tick(int(time.time()))
        self.assertFalse(self.calls)
        due = self.enable()
        restored = Monitor(self.host)
        restored.tick(due-1)
        self.assertFalse(self.calls)
        restored.tick(due)
        self.monitor.tick(due)
        self.assertEqual(self.calls,[("analyze",str(self.root)),("test",str(self.root))])
        row, = self.monitor.handle({"action":"status"}, self.admin)["rows"]
        self.assertEqual((row["passed"],row["failed"]),(1,1))
        self.assertEqual(row["last"]["trigger"],"timer")
        self.assertEqual(self.monitor.alerts()[0]["mode"],"test")
        self.monitor.handle({"action":"disable","key":"demobooks"},self.admin)
        restored.tick(due+10000)
        self.assertEqual(len(self.calls),2)

    def test_new_commit_runs_once_on_enabled_branch(self):
        due = self.enable(mode="analyze")
        self.commit()
        self.monitor.tick(due-100)
        self.monitor.tick(due-90)
        self.assertEqual(len(self.calls),1)
        self.assertEqual(self.host.checks.history("demobooks",None)[0][0]["trigger"],"commit")
        self.git("switch","-c","other")
        self.commit()
        self.monitor.tick(due)
        self.assertEqual(len(self.calls),1)
        self.assertEqual(self.monitor.plans()["demobooks"]["issue"],"changed")

    def test_changed_origin_and_disabled_tools_block_start(self):
        due = self.enable(watch=False)
        self.commit()
        self.monitor.tick(due-1)
        self.git("remote","set-url","origin","https://github.com/other/example")
        self.monitor.tick(due)
        self.assertEqual(self.monitor.plans()["demobooks"]["issue"],"origin")
        self.host.tools=False
        self.monitor.tick(due+100)
        self.assertFalse(self.calls)

    def test_invalid_input_and_unauthenticated_access(self):
        self.assertEqual(self.desktop.dispatch("monitor",json.dumps(self.settings))["status"],401)
        for args in ({"mode":"shell"},{"minutes":1},{"branch":"other"},{"watch":"yes"},{"directory":"/wrong"}):
            with self.assertRaises(Problem):
                self.enable(**args)
        self.assertFalse(self.monitor.plans())

    def test_package_summary(self):
        raw = json.dumps({"packages":[dict(package=name,kind="direct",current={"version":"1.0.0"},
                           latest={"version":version},resolvable={"version":"1.2.0"})
                           for name,version in [("old","2.0.0"),("current","1.0.0")]]})
        package, = outdated_packages(raw)
        self.assertEqual((package["name"],package["resolvable"]),("old","1.2.0"))
        with self.assertRaises(ValueError):
            outdated_packages("network error")

    def test_admin_preview_and_notification_over_desktop_transport(self):
        login = {"name":"admin", "password":"locally-tested-pass"}
        self.assertEqual(self.desktop.dispatch("setup",json.dumps(login))["status"],200)
        preview = self.desktop.dispatch("monitor",json.dumps({"action":"preview","key":"demobooks"}))
        self.assertEqual(preview["body"],{"directory":str(self.root),"branch":"main"})
        response = self.desktop.dispatch("monitor",json.dumps(self.settings))
        due = response["body"]["rows"][0]["plan"]["due"]
        self.monitor.tick(due)
        alert, = self.desktop.dispatch("snapshot","")["body"]["monitorAlerts"]
        self.assertEqual(alert["mode"],"test")
        self.assertNotIn("output",alert)

    def test_package_command_records_structured_versions(self):
        raw = json.dumps({"packages":[dict(package="demo_ui",kind="direct",
            current={"version":"1.0.0"},latest={"version":"1.4.0"},resolvable={"version":"1.2.0"})]})
        def run(mode, path):
            self.assertEqual(mode, "outdated")
            p = subprocess.Popen([sys.executable, "-c", f"print({raw!r})"],stdout=subprocess.PIPE)
            return p, p.kill
        with patch("scripts.desktop_checks.spawn", side_effect=run):
            self.host.checks.start("demobooks","outdated",str(self.root))
            self.host.checks.thread.join(4)
        row, = self.monitor.handle({"action":"status"}, self.admin)["rows"]
        self.assertEqual(row["dependencies"]["packages"][0]["latest"], "1.4.0")
        self.assertEqual(row["passed"],0)

    def test_reports_without_checkout(self):
        self.host.links.save({})
        self.store.runs.mkdir()
        (self.store.runs / "run.json").write_text(json.dumps(dict(project="demobooks",status="failed",
          recordedAt="2026-01-03T00:00:00Z",steps=[dict(argv=["flutter","test"],status="failed")])))
        row, = self.monitor.handle({"action":"status"}, self.admin)["rows"]
        self.assertIsNone(row["directory"])
        self.assertEqual(row["failed"],1)

    def benchmark(self, **args):
        data = dict(key="demobooks", action="benchEnable", minutes=60, mode="test",
                    count=3, minimum=80, maximum=0, branch="main", directory=str(self.root))
        return self.monitor.handle({**data, **args}, self.admin)

    def test_bench_serial_persistent_warning_and_archive(self):
        due = self.benchmark()["plan"]["due"]
        restored = Monitor(self.host)
        restored.tick(due - 1)
        self.assertFalse(self.calls)
        restored.tick(due)
        self.monitor.tick(due)
        self.assertEqual(len(self.calls), 3)
        alert, = self.monitor.alerts()
        self.assertEqual(alert["warning"], "Quota under target")
        self.assertNotIn("directory", alert)
        self.assertNotIn("output", alert)
        for i in range(52):
            self.host.checks.save(dict(key="demobooks", id=str(i), output="log", status="passed"))
        result = self.benchmark(action="benchDisable")
        self.assertIsNone(result["plan"])
        self.assertEqual(result["history"][0]["passed"], 0)
        restored.tick(due + 7200)
        self.assertEqual(len(self.calls), 3)

    def test_bench_rejects_bad_limits_and_blocks_dirty_or_changed_branch(self):
        for args in ({"count": 4}, {"minimum": 101}, {"maximum": -1},
                     {"minutes": True}, {"mode": "both"}, {"branch": "other"}):
            with self.assertRaises(Problem):
                self.benchmark(**args)
        due = self.benchmark(mode="analyze")["plan"]["due"]
        file = self.root / "untracked"
        file.write_text("changed")
        self.monitor.tick(due)
        self.assertEqual(self.benchmark(action="benchStatus")["plan"]["issue"], "dirty")
        file.unlink()
        self.git("switch", "-c", "different")
        self.monitor.tick(due + 3600)
        self.assertEqual(self.benchmark(action="benchStatus")["plan"]["issue"], "changed")
        self.assertFalse(self.calls)

    def test_bench_thresholds_and_regression_only_for_comparable_series(self):
        from scripts.benchmark import record
        self.benchmark(minimum=50, maximum=5)
        plan = self.monitor.bench.plans()["demobooks"]
        def save(series, passed, seconds, branch="main"):
            with self.monitor.database() as db:
                record(db, dict(plan, branch=branch), [
                    dict(series=series, commit="1"*40, status="passed" if n < passed else "failed",
                         seconds=seconds, started="2026-12-19T13:00:00Z") for n in range(3)])
        save("a", 3, 5)
        save("b", 2, 6, "other")
        save("c", 2, 5)
        history = self.benchmark(action="benchStatus")["history"]
        self.assertEqual([r["warning"] for r in history],
                         ["Success rate decreased", "Duration over time", ""])

    def test_bench_disable_during_series_stops_next_attempt(self):
        due = self.benchmark()["plan"]["due"]
        original = self.host.checks.history
        def disable(*args):
            self.benchmark(action="benchDisable")
            return original(*args)
        with patch.object(self.host.checks, "history", side_effect=disable):
            self.monitor.tick(due)
        self.assertEqual(len(self.calls), 1)
        self.assertFalse(self.benchmark(action="benchStatus")["history"])

    def test_bench_desktop_transport(self):
        self.desktop.dispatch("setup", json.dumps({"name":"admin", "password":"locally-tested-pass"}))
        payload = dict(self.settings, action="benchEnable", minutes=60, count=3,
                       minimum=90, maximum=20, mode="analyze")
        response = self.desktop.dispatch("monitor", json.dumps(payload))
        self.monitor.tick(response["body"]["plan"]["due"])
        payload["action"] = "benchStatus"
        result = self.desktop.dispatch("monitor", json.dumps(payload))
        self.assertEqual(result["body"]["history"][0]["passed"], 3)
        self.assertEqual(self.monitor.alerts(), [])

    def test_bench_and_single_checks_share_worker_without_overwriting_plans(self):
        due = self.enable(mode="test", watch=False)
        bench = self.benchmark(mode="analyze")["plan"]
        self.monitor.tick(max(due, bench["due"]))
        self.assertEqual([mode for mode, _ in self.calls], ["analyze"] * 3 + ["test"])
        self.benchmark(action="benchDisable")
        self.assertIn("demobooks", self.monitor.plans())
        row, = self.monitor.handle({"action":"status"}, self.admin)["rows"]
        self.assertTrue(row["benchmarkHistory"])
