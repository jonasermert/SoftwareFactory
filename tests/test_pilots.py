import os
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase

from scripts.projects import project
from scripts.quality import check, plan


class PilotTests(TestCase):
    def checkout(self, key, manifest):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        profile = project(key)
        for file in profile["required"]:
            path = root / file
            path.parent.mkdir(parents=True, exist_ok=True)
            path.touch()
        (root / "pubspec.yaml").write_text(manifest)
        for args in (["init", "-q"], ["remote", "add", "origin",
                                     "https://github.com/" + profile["repository"] + ".git"],
                     ["add", "."], ["-c", "user.name=Test", "-c", "user.email=test@localhost",
                                    "commit", "-qm", "fixture"]):
            subprocess.run(["git", *args], cwd=root, check=True)
        return root

    def test_widget(self):
        key = "demobutton"
        root = self.checkout(key, "name: demo_button\ndependencies:\n  flutter: {sdk: flutter}\n")
        seen = []
        def record(argv, cwd, seconds):
            if "--coverage" in argv:
                (cwd / "coverage").mkdir()
                (cwd / "coverage/lcov.info").write_text("SF:a.dart\nDA:1,1\nend_of_record\n")
            seen.append((cwd.relative_to(root).as_posix(), argv))
            return 0
        self.assertEqual(check(key, root, True, executor=record)["status"], "passed")
        self.assertEqual(seen[-1], ("example", ["flutter", "test"]))
        self.assertIn(("example", ["flutter", "pub", "get"]), seen)
        self.assertFalse(any("publish" in args for _, args in seen))
        self.assertEqual(plan(key, True)[-1][1], ["flutter", "pub", "publish", "--dry-run"])
        (root / "example/pubspec.yaml").unlink()
        with self.assertRaises(ValueError):
            check(key, root)

    def test_expenses(self):
        key = "demoexpenses"
        root = self.checkout(key, "name: demoexpenses\ndependencies:\n  flutter: {sdk: flutter}\n")
        report = check(key, root)
        self.assertEqual(report["type"], "flutter-app")
        self.assertEqual(report["tests"], 3)
        self.assertEqual(report["status"], "planned")
        self.assertIn("test/expensee_test.dart", report["steps"][-2]["argv"])
        self.assertEqual(report["steps"][-1]["argv"], ["flutter", "test", "--coverage"])
        with self.assertRaises(ValueError):
            plan(key, True)
        with self.assertRaises(ValueError):
            check("demobutton", root)

    def test_expenses_failure_skips_suite(self):
        key = "demoexpenses"
        root = self.checkout(key, "name: demoexpenses\ndependencies:\n  flutter: {sdk: flutter}\n")
        def fake_sdk(argv, cwd, seconds):
            return 1 if "test/expensee_test.dart" in argv else 0
        report = check(key, root, True, executor=fake_sdk)
        self.assertEqual(report["status"], "failed")
        self.assertEqual(report["steps"][-1]["status"], "skipped")

    def test_quality_threshold(self):
        key = "demoexpenses"
        root = self.checkout(key, "name: demoexpenses\ndependencies:\n  flutter: {sdk: flutter}\n")
        def fake(argv, cwd, seconds):
            if "--coverage" in argv:
                (cwd / "coverage").mkdir()
                (cwd / "coverage/lcov.info").write_text("SF:a.dart\nDA:1,0\nend_of_record\n")
            return 0
        report = check(key, root, True, executor=fake, minimum=80)
        self.assertEqual(report["diagnosis"], "coverage")
        self.assertEqual(report["status"], "failed")
        self.assertEqual(report["steps"][-1]["exit_code"], 0)

    def test_missing_coverage(self):
        key = "demoexpenses"
        root = self.checkout(key, "name: demoexpenses\ndependencies:\n  flutter: {sdk: flutter}\n")
        self.assertEqual(check(key, root, True, executor=lambda *_: 0)["status"], "blocked")

    def test_repaired_checkout_is_not_accepted(self):
        key = "demoexpenses"
        root = self.checkout(key, "name: demoexpenses\ndependencies:\n  flutter: {sdk: flutter}\n")
        def fake(argv, cwd, seconds):
            if argv[:2] == ["dart", "format"]:
                path = cwd / "lib/main.dart"
                if "--output=none" in argv:
                    return int(not path.read_text())
                path.write_text("void main() {}\n")
            if "--coverage" in argv:
                (cwd / "coverage").mkdir()
                (cwd / "coverage/lcov.info").write_text("SF:a.dart\nDA:1,1\nend_of_record\n")
            return 0
        report = check(key, root, True, executor=fake, repair=True)
        self.assertEqual(report["status"], "repaired")
        self.assertEqual(report["changed"], ["lib/main.dart"])

    def test_package_coverage_survives_example_checks(self):
        key = "demobutton"
        for action, expected in (("keep", "passed"), ("replace", "blocked"),
                                 ("delete", "blocked"), ("delete-and-fail", "failed")):
            with self.subTest(action=action):
                root = self.checkout(key, "name: demo_button\ndependencies:\n  flutter: {sdk: flutter}\n")
                path = root / "coverage/lcov.info"
                data = b"SF:a.dart\nDA:1,1\nend_of_record\n"

                def fake_sdk(argv, cwd, seconds):
                    if "--coverage" in argv:
                        path.parent.mkdir()
                        path.write_bytes(data)
                    if cwd == root / "example" and argv == ["flutter", "test"]:
                        if action == "replace":
                            previous = path.stat()
                            path.write_bytes(data.replace(b"a.dart", b"b.dart"))
                            os.utime(path, ns=(previous.st_atime_ns, previous.st_mtime_ns))
                        elif action.startswith("delete"):
                            path.unlink()
                        if action == "delete-and-fail":
                            return 7
                    return 0

                report = check(key, root, True, executor=fake_sdk)
                self.assertEqual(report["status"], expected)
                if action == "keep":
                    self.assertEqual(report["coverage"]["percent"], 100)
                else:
                    self.assertNotIn("coverage", report)
                if action == "delete-and-fail":
                    self.assertEqual(report["steps"][-1]["exit_code"], 7)

    def test_truncated_coverage_blocks_package_and_example(self):
        key = "demobutton"
        root = self.checkout(key, "name: demo_button\ndependencies:\n  flutter: {sdk: flutter}\n")

        def fake_sdk(argv, cwd, seconds):
            if "--coverage" in argv:
                (cwd / "coverage").mkdir()
                (cwd / "coverage/lcov.info").write_text("SF:a.dart\nDA:1,1\nLF:2\nLH:1\nend_of_record\n")
            return 0

        report = check(key, root, True, executor=fake_sdk, minimum=100)
        self.assertEqual(report["status"], "blocked")
        self.assertNotIn("coverage", report)
        self.assertEqual(report["steps"][-1]["status"], "skipped")
