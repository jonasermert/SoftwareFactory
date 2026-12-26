from pathlib import Path
from tempfile import TemporaryDirectory
import os
import unittest
from unittest.mock import patch

import yaml
from scripts import docker_start
from scripts.policy import ROOT
from scripts.access import Access


class DockerStartTest(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.db = Path(tmp.name) / "board.sqlite3"
        for ctx in (patch.dict(os.environ, FACTORY_STATE=tmp.name), patch("sys.argv", []),
                    patch("scripts.dashboard.main"), patch("sys.stdin.isatty", return_value=True)):
            ctx.start()
            self.addCleanup(ctx.stop)

    def test_interactive_bootstrap_once(self):
        with patch("scripts.access.getpass", return_value="test-container-password") as ask:
            docker_start.main()
            docker_start.main()
            self.assertEqual(ask.call_count, 2)
        with Access(self.db, {}).transaction() as db:
            self.assertEqual(tuple(db.execute("SELECT name,role FROM accounts").fetchone()), ("admin", "admin"))

    def test_detached_does_not_create_default_password(self):
        with patch("sys.stdin.isatty", return_value=False), patch("scripts.access.getpass") as ask:
            docker_start.main()
            ask.assert_not_called()
        with Access(self.db, {}).transaction() as db:
            self.assertFalse(db.execute("SELECT 1 FROM accounts").fetchone())

    def test_root_compose(self):
        config = yaml.safe_load((ROOT / "compose.reference.yaml").read_text())
        dashboard = config["services"]["dashboard"]
        self.assertEqual(dashboard["ports"], ["127.0.0.1:8765:8765"])
        self.assertIn("board:/data", dashboard["volumes"])
        self.assertTrue(dashboard["read_only"])
        self.assertTrue((ROOT / dashboard["build"]["dockerfile"]).is_file())
