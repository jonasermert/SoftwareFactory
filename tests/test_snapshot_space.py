import errno
import os
from pathlib import Path
import sqlite3
import tempfile
import unittest
from contextlib import closing
from unittest.mock import patch
from scripts.desktop_storage import snapshot, expected, checksum


class SnapshotSpace(unittest.TestCase):
    def test_failure_after_sidecar_and_retry(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "board.sqlite3"
            with closing(sqlite3.connect(source)) as db, db:
                db.execute("CREATE TABLE events(id INTEGER)")
                db.execute("INSERT INTO events VALUES(1)")
            snapshot(source, "manual")
            def contents():
                return {p.name: checksum(p) for p in source.parent.rglob("*") if p.is_file()}
            original = contents()
            replace = os.replace
            def full(src, dst):
                if dst.suffix == ".sqlite3":
                    self.assertTrue(dst.with_suffix(".sha256").exists())
                    raise OSError(errno.ENOSPC, "full")
                replace(src, dst)
            with patch("scripts.desktop_storage.os.replace", side_effect=full):
                with self.assertRaises(OSError) as exc:
                    snapshot(source, "manual")
            self.assertEqual(exc.exception.errno, errno.ENOSPC)
            self.assertEqual(contents(), original)
            target = source.parent / "backups" / snapshot(source, "manual")
            self.assertEqual(expected(target), checksum(target))
