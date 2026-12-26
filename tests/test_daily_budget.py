from pathlib import Path
import os
import tempfile
import unittest
from unittest.mock import patch
from scripts.desktop_storage import daily,snapshot
from scripts.dashboard import Store


class Budget(unittest.TestCase):
    def test_limit_with_manual_and_damaged(self):
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder)
            store=Store(root,root/"runs")
            paths=[]
            for n,kind in enumerate(["daily","manual","daily","daily"],1):
                file=root/"backups"/snapshot(store.db,kind)
                if n==4:
                    file.write_bytes(b"bad")
                os.utime(file,(n,n))
                paths.append(file)
            with patch.dict(os.environ,FACTORY_DAILY_BUDGET_BYTES="1"):
                daily(store)
            self.assertTrue(store.backup_warning)
            self.assertFalse(paths[0].exists())
            self.assertTrue(all(path.exists() for path in paths[1:]))

    def test_invalid_budget(self):
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder)
            store=Store(root,root/"runs")
            name=snapshot(store.db,"daily")
            with patch.dict(os.environ,FACTORY_DAILY_BUDGET_BYTES="-1"):
                daily(store)
            self.assertTrue(store.backup_warning)
            self.assertTrue((root/"backups"/name).exists())
