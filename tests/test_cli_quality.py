import os
import unittest
from unittest.mock import patch
from scripts.cli_quality import allowed, commands


class Quality(unittest.TestCase):
    @patch.dict(os.environ,FACTORY_CLI_TRUSTED="app")
    def test_workspace_scope(self):
        for cmd in commands("app"):
            self.assertTrue(allowed(cmd.split(),"app"))
        self.assertFalse(allowed(["check"],"other"))
        self.assertTrue(allowed("workspace check --changed --dry-run".split(),"other"))
        self.assertFalse(allowed("workspace check --changed".split(),"other"))
        self.assertTrue(allowed(["deps","why","collection"],"app"))
        for raw in ("deps why --project","deps why ../alias","check --project other","deps upgrade foo"):
            self.assertFalse(allowed(raw.split(),"app"))
