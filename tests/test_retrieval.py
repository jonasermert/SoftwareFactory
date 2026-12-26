from pathlib import Path
import json
import subprocess
from tempfile import TemporaryDirectory
from unittest import TestCase

from scripts.retrieval import build, bundle, search


class RetrievalTests(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.state = Path(tmp.name)
        self.root = self.state / "checkout"
        self.root.mkdir()
        self.key = "softwarefactory"
        self.git("init", "-q")
        self.git("remote", "add", "origin", "https://github.com/jonasermert/softwarefactory.git")
        (self.state / "projects.json").write_text(json.dumps({self.key: str(self.root)}))
        for filename, text in {
            "factory/factory.yaml": "name: softwarefactory",
            "README.md": "# Intro\n" + "Long line " * 150 + "\n# Access\nSession revoked",
            "docs/checks.md": "# Reports\nLCOV Coverage",
            "lib/main.dart": "void verifyLedger() {}",
            ".env": "private",
            "lib/secrets.dart": "hidden",
            "lib/ignored.g.dart": "generated",
        }.items():
            path = self.root / filename
            path.parent.mkdir(exist_ok=True)
            path.write_text(text)
        (self.root / "lib/link.dart").symlink_to("../.env")
        self.git("add", ".")
        self.git("commit", "-qm", "test")

    def git(self, *args):
        return subprocess.check_output(["git", "-c", "user.name=Testing", "-c",
                                        "user.email=test@localhost", *args], cwd=self.root, text=True).strip()

    def find(self, query, **kwargs):
        return search(self.state, self.key, query, **kwargs)

    def test_semantic_and_literal(self):
        build(self.state, self.key)
        hit = self.find("linecoverage")["hits"][0]
        self.assertEqual(hit["path"], "docs/checks.md")
        self.assertFalse(self.find("linecoverage", mode="literal")["hits"])
        self.assertEqual(self.find("Ledger", mode="literal")["hits"][0]["path"], "lib/main.dart")

    def test_long_lines_and_provenance(self):
        meta = build(self.state, self.key)
        hit = self.find("revoked")["hits"][0]
        self.assertEqual(hit["path"], "README.md")
        self.assertTrue(hit["url"].endswith(meta["head"] + "/README.md#L3-L4"))
        self.assertEqual(len(self.find("long", mode="literal")["hits"]), 2)

    def test_exclude_worktree_links_and_generated(self):
        (self.root / "lib/main.dart").write_text("uncommitted")
        meta = build(self.state, self.key)
        self.assertEqual(meta["files"], 3)
        for word in ("uncommitted", "private", "hidden", "generated"):
            self.assertFalse(self.find(word)["hits"])

    def test_stale_rebuild_and_origin(self):
        self.assertEqual(self.find("test")["status"], "missing")
        build(self.state, self.key)
        self.git("commit", "--allow-empty", "-qm", "update")
        result = self.find("LCOV")
        self.assertEqual(result["status"], "stale")
        self.assertFalse(bundle(result)["sources"])
        build(self.state, self.key)
        self.assertTrue(bundle(self.find("LCOV"))["sources"])
        self.git("remote", "set-url", "origin", "https://github.com/sample_apps/another.git")
        self.assertEqual(self.find("LCOV")["status"], "unavailable")

    def test_limits_and_scope(self):
        build(self.state, self.key)
        self.assertEqual(search(self.state, "demobutton", "Ledger")["status"], "missing")
        for args in [dict(limit=0), dict(limit=11), dict(mode="other")]:
            with self.assertRaises(ValueError):
                self.find("test", **args)
        with self.assertRaises(ValueError):
            self.find("x"*241)
        with self.assertRaises(ValueError):
            search(self.state, "../outside", "test")
        self.assertNotIn(str(self.root), json.dumps(bundle(self.find("Ledger"))))

    def test_corrupt_index(self):
        build(self.state, self.key)
        (self.state / "knowledge/softwarefactory.json").write_text("{")
        self.assertEqual(self.find("LCOV")["status"], "unavailable")
