import json
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch
from zipfile import ZipFile

from scripts.verify import CHECKS, REQUIRED_WEB, acceptance, digest, inspect_bundle


class VerificationTests(TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.binary = self.folder / "factory-linux-x86_64"
        self.binary.write_text("test-only")
        self.archive = self.folder / "dashboard-2.0.0-rc.2.zip"
        (self.folder / "manifest.json").write_text(json.dumps({
            "head": "a"*40, "version": "2.0.0-rc.2", "binary": self.binary.name, "status": "candidate"}))
        (self.folder / "RELEASE.md").write_text("Draft")
        self.write_zip(REQUIRED_WEB)

    def write_zip(self, names):
        with ZipFile(self.archive, "w") as archive:
            for name in names:
                archive.writestr(name, "placeholder")
        lines = [f"{digest(p)}  {p.name}" for p in self.folder.iterdir() if p.name != "SHA256SUMS"]
        (self.folder / "SHA256SUMS").write_text("\n".join(lines))

    def verify(self):
        return inspect_bundle(self.folder, "a"*40, "2.0.0-rc.2")

    def test_checks_open_by_default(self):
        report, template = acceptance(self.verify(), None)
        self.assertEqual(report["pending"], list(CHECKS))
        self.assertFalse(report["readyForReview"])
        for check in template["checks"].values():
            check.update(status="passed", evidence="test fixture")
        with patch("scripts.pilot.release_proof", return_value=None), self.assertRaises(ValueError):
            acceptance(report, template)
        with patch("scripts.pilot.release_proof", return_value="other"), self.assertRaises(ValueError):
            acceptance(report, template)
        with patch("scripts.pilot.release_proof", return_value="test fixture"):
            self.assertTrue(acceptance(report, template)[0]["readyForReview"])
        template["checks"]["campaign"]["status"] = "pending"
        template["checks"]["browser"]["status"] = "failed"
        self.assertFalse(acceptance(report, template)[0]["readyForReview"])

    def test_stale_evidence(self):
        report, template = acceptance(self.verify(), None)
        for key in ("bundle", "head", "version"):
            with self.assertRaises(ValueError):
                acceptance(report, dict(template, **{key: "wrong"}))
        template["checks"]["warp"]["status"] = "passed"
        with self.assertRaises(ValueError):
            acceptance(report, template)

    def test_wrong_commit(self):
        with self.assertRaises(ValueError):
            inspect_bundle(self.folder, "b"*40, "2.0.0-rc.2")

    def test_modified_binary(self):
        self.binary.write_text("changed")
        with self.assertRaises(ValueError):
            self.verify()

    def test_missing_resource_and_bad_path(self):
        for names in (REQUIRED_WEB - {"Status.js"}, REQUIRED_WEB | {"../other"}):
            self.write_zip(names)
            with self.assertRaises(ValueError):
                self.verify()

    def test_duplicates(self):
        path = self.folder / "SHA256SUMS"
        path.write_text(path.read_text() + "\n" + path.read_text().splitlines()[0])
        with self.assertRaises(ValueError):
            self.verify()

    def test_symlink(self):
        (self.folder / "extra").symlink_to(self.binary)
        with self.assertRaises(ValueError):
            self.verify()
