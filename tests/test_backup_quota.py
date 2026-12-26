from pathlib import Path
import os
import tempfile
import unittest
from scripts.dashboard import Store
from scripts.desktop_storage import snapshot
from scripts.backup_quota import plan


class Quota(unittest.TestCase):
    def test_protect_latest_verified_and_all_manual(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            store = Store(root, root / "runs")
            names = []
            for n, kind in enumerate(("daily", "manual", "daily", "daily"), 1):
                name = snapshot(store.db, kind)
                path = root / "backups" / name
                if n == 4:
                    path.write_bytes(b"bad")
                os.utime(path, (n, n))
                names.append(name)
            before = list((root/"backups").iterdir())
            result = plan(root, 0)
            self.assertEqual(result["keep"], names[2])
            self.assertEqual(result["candidates"], [names[0]])
            self.assertGreater(result["shortfall"], 0)
            self.assertEqual(plan(root, result["totalBytes"])["candidates"], [])
            self.assertCountEqual(before, (root/"backups").iterdir())
