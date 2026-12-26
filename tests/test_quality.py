import subprocess
import sys
from pathlib import Path
from unittest import TestCase
from unittest.mock import patch

from scripts.quality import check, commands, execute


class QualityTests(TestCase):
    def test_plans(self):
        self.assertEqual(commands("dart-package")[-1][1], ["dart", "test"])
        self.assertEqual(commands("flutter-app")[-1][1], ["flutter", "test", "--coverage"])
        with self.assertRaises(ValueError):
            commands("shell")

    def test_process(self):
        self.assertEqual(execute([sys.executable, "-c", "exit(7)"], Path.cwd(), 3), 7)
        with self.assertRaises(subprocess.TimeoutExpired):
            execute([sys.executable, "-c", "import time; time.sleep(10)"], Path.cwd(), 0.1)

    @patch("scripts.quality.git", return_value="")
    @patch("scripts.quality.identify", return_value={"head": ""})
    def test_status(self, identify, git):
        def simulate(result):
            def run(*args):
                if isinstance(result, BaseException):
                    raise result
                return result
            return check("softwarefactory", Path.cwd(), True, executor=run)
        for value, expected in ((7, "failed"), (KeyboardInterrupt(), "cancelled"),
                                (FileNotFoundError(), "blocked"),
                                (subprocess.TimeoutExpired("test", 1), "timeout")):
            report = simulate(value)
            self.assertEqual(report["status"], expected)
            self.assertEqual(report["steps"][-1]["status"], "skipped")
        self.assertEqual(simulate(0)["status"], "passed")
        self.assertEqual(check("softwarefactory", Path.cwd())["status"], "planned")
        git.return_value = "dirty"
        with self.assertRaises(ValueError):
            simulate(0)
