from pathlib import Path
import tempfile
import unittest
from scripts.feature_kit import generate, identifier


class Generator(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        (self.root/"pubspec.yaml").write_text("name: notes")

    def test_preview_repeat_and_override(self):
        self.assertEqual(identifier("ÖffneStraße"), "oeffne_strasse")
        with self.assertRaises(ValueError):
            identifier("../123")
        self.assertEqual(len(generate(self.root,"Order List")["pending"]), 5)
        self.assertEqual(len(list(self.root.iterdir())), 1)
        files = generate(self.root,"Order List",apply=True)["written"]
        self.assertEqual(len(files), 5)
        self.assertIn("overrideWithValue", (self.root/"test/features/order_list/page_test.dart").read_text())
        self.assertEqual(generate(self.root,"Order List",apply=True), dict(pending=[], conflicts=[], written=[]))

    def test_conflict_blocks_every_file(self):
        old = self.root / "lib/modules/notes/page.dart"
        old.parent.mkdir(parents=True)
        old.write_text("custom")
        result = generate(self.root, "notes", "module", True)
        self.assertEqual(result["conflicts"], ["lib/modules/notes/page.dart"])
        self.assertFalse((old.parent/"repository.dart").exists())
        self.assertEqual(old.read_text(), "custom")


    def test_parent_file_blocks_every_output(self):
        (self.root / "factory").write_text("reserved")
        result = generate(self.root, "notes", apply=True)
        self.assertEqual(len(result["conflicts"]), 2)
        self.assertFalse(result["written"])
        self.assertFalse((self.root / "lib").exists())
        self.assertFalse((self.root / "test").exists())

    def test_module_wiring(self):
        import json
        result = generate(self.root, "Note List", profile="module", apply=True)
        self.assertEqual(len(result["written"]), 5)
        module = self.root / "lib/modules/note_list"
        source = (module / "repository.dart").read_text()
        self.assertIn("sealed class NoteListResult", source)
        self.assertIn("implements NoteListRepository", source)
        self.assertIn("NoteListFailure('load_failed')", source)
        page = (module / "page.dart").read_text()
        for word in ("FutureProvider.autoDispose", "loading:", "error:", "ref.invalidate"):
            self.assertIn(word, page)
        proposal = self.root / "factory/proposals/note_list"
        self.assertIn("'/note-list'", (proposal / "route.txt").read_text())
        self.assertEqual(json.loads((proposal / "keys.json").read_text()),
                         ["noteListTitle", "noteListRetry", "noteListLoadError"])
        self.assertFalse(generate(self.root, "Note List", "module", True)["pending"])
