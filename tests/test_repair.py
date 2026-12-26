from pathlib import Path
import subprocess
import time
from tempfile import TemporaryDirectory
from unittest import TestCase

from scripts.repair import diagnose, repair_format, tracked_sources

CHECK = ["dart", "format", "--output=none", "--set-exit-if-changed", "."]


class RepairTests(TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        for name in ("lib/main.dart", "test/main_test.dart", "lib/model.g.dart", "bin/app.dart"):
            path = self.root / name
            path.parent.mkdir(exist_ok=True)
            path.write_text("// GENERATED CODE" if name.startswith("bin") else "void main(){}")
        for args in (["init", "-q"], ["add", "."], ["-c", "user.name=Test",
                     "-c", "user.email=test@localhost", "commit", "-qm", "start"]):
            subprocess.run(["git", *args], cwd=self.root, check=True)
        self.history = []

    def attempt(self, executor, limit=3):
        return repair_format(self.root, CHECK, executor, time.monotonic() + 10, limit, self.history)

    def test_classification(self):
        for name, kind in (("analyze", "analysis"), ("test", "test"), ("build", "build"),
                           ("pub", "dependencies"), ("other", "unknown")):
            self.assertEqual(diagnose(["flutter", name], "failed")[0], kind)
        self.assertEqual(diagnose(CHECK, "timeout")[0], "timeout")

    def test_repair_and_recheck(self):
        def execute(argv, root, seconds):
            path = root / "lib/main.dart"
            if argv == CHECK:
                return int(path.read_text() != "void main() {}\n")
            self.assertEqual(argv, ["dart", "format", "lib/main.dart"])
            path.write_text("void main() {}\n")
            return 0
        self.assertEqual(self.attempt(execute), 0)
        self.assertEqual(self.history[0]["verify_exit"], 0)

    def test_no_progress(self):
        self.assertEqual(self.attempt(lambda argv, *_: int(argv == CHECK)), 1)
        self.assertEqual(len(self.history), 1)

    def test_budget(self):
        def execute(argv, root, seconds):
            if argv == CHECK:
                return 1
            (root / "lib/main.dart").write_text(str(len(self.history)))
            return 0
        self.assertEqual(self.attempt(execute, 2), 1)
        self.assertEqual(len(self.history), 2)

    def test_rejects_symlink(self):
        path = self.root / "lib/main.dart"
        path.unlink()
        path.symlink_to(self.root / "test/main_test.dart")
        with self.assertRaises(ValueError):
            tracked_sources(self.root)

    def test_does_not_retry_tool_failure(self):
        self.assertEqual(self.attempt(lambda *_: 65), 65)
        self.assertEqual(len(self.history), 1)
