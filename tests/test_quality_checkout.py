"""Real Git and LCOV, deterministic SDK substitute. No network or device."""
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase

from scripts.quality import check


class CheckoutEvidence(TestCase):
    def git(self, *args):
        return subprocess.check_output(
            ["git", "-C", str(self.root), *args], text=True
        ).strip()

    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.git("init", "-q")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        (self.root / ".gitignore").write_text("coverage/\n.dart_tool/\n")
        (self.root / "pubspec.yaml").write_text(
            "name: demo\ndependencies:\n  flutter: {sdk: flutter}\n"
        )
        self.source = self.root / "lib/main.dart"
        self.source.parent.mkdir()
        self.source.write_text("void main() {}\n")
        self.git("add", ".")
        self.git("commit", "-qm", "baseline")

    def verify(self, change):
        def sdk(args, cwd, timeout):
            if "--coverage" in args:
                report = cwd / "coverage/lcov.info"
                report.parent.mkdir()
                report.write_text("SF:lib/main.dart\nDA:1,1\nend_of_record\n")
                change()
            return 0

        return check(None, self.root, run=True, executor=sdk, minutes=1)

    def test_ignored_build_output(self):
        result = self.verify(lambda: (self.root / ".dart_tool").mkdir())
        self.assertEqual(result["status"], "passed")
        self.assertEqual(result["head"], self.git("rev-parse", "HEAD"))

    def test_new_source_blocks_even_with_full_coverage(self):
        result = self.verify(lambda: self.source.with_name("new.dart").touch())
        self.assertEqual(result["coverage"]["percent"], 100)
        self.assertEqual(result["status"], "blocked")

    def test_staged_change_hidden_by_restoring_worktree(self):
        def change():
            original = self.source.read_text()
            self.source.write_text("// staged\n")
            self.git("add", "lib/main.dart")
            self.source.write_text(original)

        result = self.verify(change)
        self.assertEqual(self.git("diff", "HEAD"), "")
        self.assertEqual(result["status"], "blocked")

    def test_commit_changed_during_run(self):
        result = self.verify(lambda: self.git("commit", "--allow-empty", "-qm", "new"))
        self.assertEqual(result["status"], "blocked")

    def test_tracked_edit(self):
        result = self.verify(lambda: self.source.write_text("// edited\n"))
        self.assertEqual(result["status"], "blocked")
