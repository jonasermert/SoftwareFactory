import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from unittest import TestCase

from scripts.quality import plan
from scripts.release import bump, export, prepare, require_evidence


class ReleaseTests(TestCase):
    def test_version(self):
        for msg, expected in (("fix: x", "1.2.4"), ("feat(ui): x", "1.3.0"),
                              ("fix!: x", "2.0.0"), ("feat: x\n\nBREAKING CHANGE: x", "2.0.0")):
            self.assertEqual(bump("1.2.3", [msg]), expected)
        self.assertEqual(bump("0.3.4+7", ["feat: x"]), "0.4.0+8")
        with self.assertRaises(ValueError):
            bump("1.0.0-pre", ["fix: x"])

    def test_report_binding(self):
        identity = dict(repository="example", head="abc", type="warp-factory")
        report = dict(identity, project="demo", status="passed",
                      steps=[dict(status="passed", exit_code=0)])
        for k, v in (("head", "old"), ("status", "planned"), ("steps", []),
                     ("steps", [{"status": "skipped"}]), ("project", "x")):
            with self.assertRaises(ValueError):
                require_evidence({**report, k: v}, "demo", identity)

    def test_incomplete_plan(self):
        identity = dict(repository="example", head="abc", type="warp-factory")
        report = dict(identity, project="softwarefactory", status="passed",
                      steps=[dict(status="passed", exit_code=0, argv=["true"], cwd=".")])
        with self.assertRaises(ValueError):
            require_evidence(report, "softwarefactory", identity)

    def test_invalid_claims(self):
        key = "demoexpenses"
        identity = dict(repository="example", head="abc", type="flutter-app")
        report = dict(identity, project=key, status="passed", minimum=80,
                      steps=[dict(status="passed", exit_code=0, cwd=cwd, argv=argv)
                             for cwd, argv in plan(key)])
        for covered, total, minimum in ((79, 100, 80), (90, 100, 50), (0, 0, 80), (101, 100, 80)):
            with self.assertRaises(ValueError):
                require_evidence(dict(report, coverage=dict(passed=True, covered=covered,
                                 total=total, minimum=minimum)), key, identity)

    def test_invalid_step_data(self):
        key = "softwarefactory"
        identity = dict(repository="example", head="abc", type="warp-factory")
        steps = [dict(status="passed", exit_code=0, cwd=cwd, argv=argv) for cwd, argv in plan(key)]
        report = dict(identity, project=key, status="passed", steps=steps)
        require_evidence(report, key, identity)
        for changes in ({"exit_code": False}, {"argv": ["other", *steps[0]["argv"][1:]]},
                        {"argv": None}):
            with self.assertRaises(ValueError):
                require_evidence(dict(report, steps=[{**steps[0], **changes}, *steps[1:]]), key, identity)

    def test_bundle_and_manifest(self):
        with TemporaryDirectory() as temp:
            root = Path(temp) / "project"
            root.mkdir()
            def git(*args):
                return subprocess.check_output(["git", "-c", "user.name=Test", "-c",
                    "user.email=test@localhost", *args], cwd=root, text=True).strip()
            git("init", "-q")
            git("remote", "add", "origin", "https://github.com/sample_apps/demobutton.git")
            for name in ("lib/demo_button.dart", "example/pubspec.yaml", "example/lib/main.dart"):
                file = root / name
                file.parent.mkdir(parents=True, exist_ok=True)
                file.touch()
            (root / "pubspec.yaml").write_text("name: demo_button\nversion: 0.1.0\ndependencies:\n  flutter: {sdk: flutter}\n")
            git("add", ".")
            git("commit", "-qm", "base")
            (root / "lib/demo_button.dart").write_text("// change")
            git("commit", "-qam", "feat: Outline")
            report = dict(project="demobutton", repository="sample_apps/demobutton",
                          head=git("rev-parse", "HEAD"), status="passed", coverage={"passed": True, "covered": 9, "total": 10, "minimum": 0},
                          steps=[dict(status="passed", exit_code=0, cwd=cwd, argv=argv)
                                 for cwd, argv in plan("demobutton")])
            draft = prepare("demobutton", root, "HEAD~1", None, report)
            target = Path(temp) / "draft"
            export(draft, target)
            self.assertEqual(json.loads((target / "release.json").read_text())["version"], "0.2.0")
            git("apply", "--check", str(target / "pubspec.patch"))
            self.assertEqual(git("status", "--porcelain"), "")
            with self.assertRaises(FileExistsError):
                export(draft, target)
            with self.assertRaises(ValueError):
                prepare("demobutton", root, "HEAD", None, report)
