from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock

from scripts.dashboard import Store
from scripts.desktop import session
from scripts.desktop_updates import ASSETS, Updates, check, installed, version_key
from scripts.github_api import Problem


def release(version="2.0.0-rc.11", **extra):
    return dict({"tag_name": "windows-v" + version, "prerelease": "-rc." in version, "draft": False,
                 "assets": [dict(name=name, state="uploaded", size=1) for name in ASSETS]}, **extra)


class DesktopUpdates(unittest.TestCase):
    def test_numeric_order_and_stable(self):
        client = Mock()
        client.api.return_value = [release("2.0.0"), release("2.1.0-rc.10"), release("2.1.0-rc.9")]
        self.assertEqual(check(client, "2.0.0-rc.11", False), dict(status="available", latest="2.0.0"))
        self.assertEqual(check(client, "2.0.0", True)["latest"], "2.1.0-rc.10")
        self.assertEqual(check(client, "2.1.0", True)["status"], "current")
        self.assertEqual(check(client, "2.0.0", False)["status"], "current")

    def test_skip_missing_assets_drafts_and_foreign_tags(self):
        client = Mock()
        partial = release()
        partial["assets"][0]["size"] = 0
        client.api.return_value = [partial, release(assets=[]), release(draft=True),
                                   release(tag_name="v2.0.0"), release("2.0.0/../../evil"),
                                   release("2.0.0-rc.09"), release(prerelease=False)]
        self.assertEqual(check(client, "1.0.0", True), dict(status="empty"))

    def test_pagination_and_failure(self):
        client = Mock()
        client.api.side_effect = [[release()] * 100, [release("2.1.0")]]
        self.assertEqual(check(client, "1.0.0", False)["latest"], "2.1.0")
        client.api.side_effect = [[release()] * 100, Problem("limited")]
        with self.assertRaisesRegex(Problem, "limited"):
            check(client, "1.0.0", True)

    def test_version_is_local_and_failure_is_scoped(self):
        catalog = Mock()
        updates = Updates()
        user = {"sid": 1}
        self.assertEqual(updates.handle({"action":"version"}, user, catalog)["installed"], installed())
        version_key(installed())
        catalog.client.assert_not_called()
        catalog.client.return_value.api.side_effect = Problem("network")
        updates.handle({"action":"check", "previews":True}, user, catalog)
        updates.thread.join(2)
        self.assertEqual(updates.handle({"action":"status"}, user, catalog)["status"], "network")
        self.assertEqual(updates.handle({"action":"status"}, {"sid":2}, catalog)["status"], "idle")

    def test_no_access_without_admin(self):
        with tempfile.TemporaryDirectory() as tmp:
            store = Store(Path(tmp), Path(tmp))
            desktop = session(store)
            self.assertEqual(desktop.dispatch("updates", '{}')["status"], 401)
            store.access.bootstrap("admin", "locally-tested-pass")
            with store.access.transaction() as db:
                store.access.save_user(db, dict(name="tester", password="locally-tested-pass",
                    role="viewer", projects=[], enabled=True),True)
            desktop.dispatch("login", '{"name":"tester","password":"locally-tested-pass"}')
            self.assertEqual(desktop.dispatch("updates", '{"action":"version"}')["status"], 403)
