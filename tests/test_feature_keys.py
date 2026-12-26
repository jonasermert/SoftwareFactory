from pathlib import Path
import tempfile
import unittest
from scripts.feature_kit import generate


class Keys(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root=Path(temp.name)
        (self.root/"pubspec.yaml").write_text("name: sample")

    def test_existing_translation(self):
        (self.root/"l10n.yaml").write_text("arb-dir: strings")
        (self.root/"strings").mkdir()
        (self.root/"strings/de.arb").write_text('{"cartRetry":"Neu"}')
        result=generate(self.root,"cart",apply=True)
        self.assertEqual(result["conflicts"],["strings/de.arb"])
        self.assertFalse((self.root/"lib").exists())

    def test_other_feature(self):
        other=self.root/"factory/proposals/other"
        other.mkdir(parents=True)
        (other/"keys.json").write_text('["cartTitle"]')
        self.assertFalse(generate(self.root,"cart",apply=True)["written"])

    def test_repeat(self):
        self.assertEqual(len(generate(self.root,"cart",apply=True)["written"]),5)
        self.assertEqual(generate(self.root,"cart",apply=True),dict(pending=[],written=[],conflicts=[]))

    def test_external(self):
        (self.root/"l10n.yaml").write_text("arb-dir: ../private")
        with self.assertRaises(ValueError):
            generate(self.root,"cart",apply=True)
