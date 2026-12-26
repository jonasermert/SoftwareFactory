import hashlib
from io import BytesIO
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from scripts import reference_sources as sources


class SourceTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_hash_before_write_and_offline_reuse(self):
        target = self.root / sources.ARCHIVE
        with patch("urllib.request.urlopen", return_value=BytesIO(b"bad")):
            with self.assertRaises(ValueError):
                sources.mirror(self.root)
        self.assertFalse(target.exists())
        with patch.object(sources, "DIGEST", hashlib.sha256(b"ok").hexdigest()), patch(
                "urllib.request.urlopen", return_value=BytesIO(b"ok")) as fetch:
            sources.mirror(self.root)
            sources.mirror(self.root)
            target.write_bytes(b"corrupt")
            with self.assertRaises(ValueError):
                sources.mirror(self.root)
            fetch.assert_called_once()
            self.assertEqual(target.read_bytes(), b"corrupt")

    def test_git_objects_and_both_consumers(self):
        def git(*args):
            return subprocess.check_output(
                ["git", "-C", str(self.root), "-c", "user.name=Test",
                 "-c", "user.email=test@example.invalid", *args], text=True).strip()

        def write(path, data):
            file = self.root / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(data, encoding="utf-8")

        git("init", "-q")
        write("pubspec.yaml", "name: windows_sample")
        write("lib/main.dart", "void main() {}")
        write("windows/runner/main.cpp", "int wWinMain() {}")
        for suffix in ("web", "windows", "platform_interface"):
            write(sources.MONO + suffix + "/pubspec.yaml", "name: url_launcher_" +
                  suffix + "\ndependencies:\n  url_launcher_platform_interface: ^2.2.0")
        git("add", ".")
        git("commit", "-qm", "snapshot")
        sha = git("rev-parse", "HEAD")
        sources.check_tree(self.root, "windows", sha)
        sources.check_tree(self.root, "monorepo", sha)
        write(sources.MONO + "windows/pubspec.yaml", "name: url_launcher_windows")
        write("windows/runner/main.cpp", "// missing")
        git("commit", "-qam", "broken")
        for role in ("monorepo", "windows"):
            with self.assertRaisesRegex(ValueError, "Commit"):
                sources.check_tree(self.root, role, sha)
            with self.assertRaises(ValueError):
                sources.check_tree(self.root, role, git("rev-parse", "HEAD"))
