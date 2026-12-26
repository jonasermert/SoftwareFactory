"""Existing local data remains usable after the dashboard language change."""
import unittest

from scripts.access import Denied
from scripts.extensions.p077 import match, validate
from scripts.extensions.p092 import public


class EnglishCompatibility(unittest.TestCase):
    def test_existing_devices_match_new_screen_names(self):
        for old, current in (("kompakt", "compact"), ("mittel", "medium"), ("breit", "wide")):
            with self.subTest(screen=current):
                target = dict(kind="Android", system="15", screen=current)
                device = dict(target, screen=old, tests=["integration"])
                self.assertEqual(match(target, [device]), [device])
                self.assertEqual(device["screen"], old)
                with self.assertRaises(Denied):
                    validate([target, dict(target, screen=old)])

    def test_public_incident_translates_legacy_values_without_modifying_source(self):
        item = dict(component="api", severity="hoch", stage="Beobachtung",
                    at=123, published="Monitoring", notes=["internal"])
        self.assertEqual(public(item), dict(component="api", severity="high",
                         stage="Observation", at=123, published="Monitoring"))
        self.assertEqual(item["stage"], "Beobachtung")
        self.assertEqual(item["severity"], "hoch")

    def test_project_labels_map_to_registry_keys(self):
        from scripts.extensions.p096 import profile, proposal

        for flutter in (False, True):
            for app in (False, True):
                spec = dict(name="sample", environment={"sdk": "^3.0.0"},
                            dependencies={"flutter": {}} if flutter else {})
                path = "pubspec.yaml"
                item = profile(spec, ["lib/main.dart"] if app else [], path)
                entry = proposal("sample_apps/Sample", "sample", {path: item}, path, "Test")
                kind = ("flutter" if flutter else "dart") + ("-app" if app else "-package")
                self.assertEqual(entry["type"], kind)

    def test_windows_build_modes_are_flutter_identifiers(self):
        from pathlib import Path
        import re

        root = Path(__file__).resolve().parents[1]
        text = (root / "apps/factory_windows/windows/CMakeLists.txt").read_text()
        config = re.search(r'set\(CMAKE_CONFIGURATION_TYPES\s+"([^"]+)"', text)
        self.assertIsNotNone(config)
        self.assertEqual(config[1].split(";"), ["Debug", "Profile", "Release"])
