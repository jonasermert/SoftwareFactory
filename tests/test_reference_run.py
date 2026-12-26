from copy import deepcopy
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from scripts import reference_run as run


class HostTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.plan = run.pins()
        self.roots = {role: self.root for role in run.ROLES}
        for role in run.ROLES:
            self.plan[role]["owner"] = "team-" + role

    def capture(self, host):
        return run.capture(host, self.roots, self.root, self.plan)

    def test_missing_sources_and_sdk(self):
        report = self.capture("first")
        for row in report["rows"].values():
            self.assertIn("dart missing", row["blockers"])
            self.assertIn("Source missing or deviating", row["blockers"])
        self.assertNotIn(str(self.root), json.dumps(report))
        self.assertNotIn("team-", json.dumps(report))

    @patch("scripts.reference_run.platform.system", return_value="Windows")
    @patch("scripts.reference_run.probe", return_value=[])
    def test_two_hosts_and_owner_for_drift(self, *_):
        cache = self.root / "bin/cache"
        (cache / "dart-sdk/bin").mkdir(parents=True)
        (cache / "dart-sdk/bin/dart.exe").touch()
        (self.root / "bin/flutter.bat").touch()
        (cache / "flutter.version.json").write_text(
            '{"frameworkVersion":"3.44.0","dartSdkVersion":"3.12.0"}', encoding="utf-8")
        old, new = self.capture("first"), self.capture("second")
        self.assertFalse(old["gaps"])
        for row in old["rows"].values():
            self.assertFalse(row["blockers"])
        self.assertFalse(run.compare(old, new, self.plan)["rows"]["app"]["changed"])
        old["rows"]["app"]["sdk"]["dart"] = "3.11.0"
        old["rows"]["app"]["fixture"] = "different"
        diff = run.compare(old, new, self.plan)["rows"]["app"]
        self.assertEqual(diff["changed"], ["fixture", "sdk"])
        self.assertEqual(diff["owner"], "team-app")
        (cache / "dart-sdk/bin/dart.exe").unlink()
        self.assertIsNone(run.sdk_versions(self.root)["dart"])

    def test_invalid_baseline_and_wrong_pin(self):
        old = self.capture("first")
        with self.assertRaises(ValueError):
            run.compare(old, self.capture("FIRST"), self.plan)
        bad = deepcopy(old)
        bad["rows"]["package"]["elapsed_us"] = True
        with self.assertRaises(ValueError):
            run.compare(bad, self.capture("second"), self.plan)
        self.plan["windows"]["commit"] = "main"
        with self.assertRaises(ValueError):
            self.capture("second")
