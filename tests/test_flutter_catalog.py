from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from scripts.projects import inspect, project, registry
from scripts.quality import check, plan


class FlutterCatalogTest(unittest.TestCase):
    def test_examples(self):
        items = registry()
        self.assertEqual(items["demomeals"]["name"], "demo_meals")
        self.assertEqual(items["demobooks"]["repository"], "sample_apps/demobooks")
        self.assertEqual(items["demobutton"]["type"], "flutter-package")

    def test_nested_plan(self):
        for key, folder in (("demonested", "app"),):
            self.assertEqual({cwd for cwd, _ in plan(key)}, {folder})

    def test_nested_coverage(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            app = root / "app"
            (app / "lib").mkdir(parents=True)
            (app / "lib/main.dart").touch()
            (app / "pubspec.yaml").write_text("name: demonested\ndependencies:\n  flutter: {sdk: flutter}\n")
            info = inspect(root, project("demonested"))
            self.assertEqual(info["directory"], "app")

            def execute(argv, cwd, seconds):
                self.assertEqual(cwd, app)
                if "--coverage" in argv:
                    (app / "coverage").mkdir()
                    (app / "coverage/lcov.info").write_text("SF:lib/main.dart\nDA:1,1\nend_of_record\n")
                return 0

            with patch("scripts.quality.identify", return_value=dict(info, head="")), patch("scripts.quality.git", return_value=""):
                result = check("demonested", root, run=True, executor=execute)
            self.assertEqual(result["status"], "passed", result)

    def test_reject_linked_folder(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "app").symlink_to(root.parent, target_is_directory=True)
            with self.assertRaises(ValueError):
                inspect(root, project("demonested"))
