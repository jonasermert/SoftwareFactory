import base64
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from scripts.dashboard import Store
from scripts.desktop import session
from scripts.desktop_github import DesktopGithub
from scripts.github_api import Client, Device, Problem, DEVICE_URL
from scripts.github_catalog import reconcile, repositories
from scripts.policy import ROOT
from scripts.projects import registry


def repo(number=1, name="demomeals", **values):
    return dict({"id": number, "name": name, "owner": {"login": "sample_apps"}, "fork": False,
                 "default_branch": "main", "private": True, "pushed_at": "today"}, **values)


class Fake(Client):
    def __init__(self, repos):
        self.items = repos
        self.calls = []
        self.failure = None

    def api(self, path, graphql=None):
        self.calls.append(path)
        if path == "user":
            return {"login": "sample_apps"}
        if path.startswith("user/repos?"):
            start = (int(path.split("=")[-1]) - 1) * 100
            return self.items[start:start + 100]
        if self.failure:
            raise Problem(self.failure)
        if "/trees/" in path:
            return dict(truncated=False, tree=[
                dict(type="blob", sha="a"*40, path="app/pubspec.yaml"),
                dict(type="blob", sha="b"*40, path="app/lib/main.dart"),
                dict(type="blob", sha="c"*40, path="example/pubspec.yaml")])
        content = b"name: demo_meals\ndependencies:\n  flutter: {sdk: flutter}"
        return dict(sha="a"*40, encoding="base64", content=base64.b64encode(content).decode())


class CatalogTests(unittest.TestCase):
    def test_seed_ids(self):
        ids = json.loads((ROOT / "config/github_ids.json").read_text())
        self.assertEqual(len(set(ids.values())), len(ids))
        self.assertEqual(set(ids), {"softwarefactory"})
        # The shipped catalog holds the factory and invented samples, nobody's projects.
        self.assertEqual({p["repository"].split("/")[0] for k, p in registry().items()
                          if k != "softwarefactory"}, {"sample_apps"})

    def test_pagination_owner_and_fork(self):
        client = Fake([repo(i, fork=True) for i in range(100)] +
                      [repo(101, owner={"login": "other"}), repo(102)])
        self.assertEqual(list(repositories(client)), [repo(102)])
        self.assertEqual(len(client.calls), 3)

    def test_rename_reuse_and_disappearance(self):
        client = Fake([repo()])
        projects, cache, counts = reconcile(client, {}, {}, lambda *_: None)
        self.assertEqual(counts["added"], 1)
        self.assertEqual(projects["demomeals"]["directory"], "app")
        self.assertTrue(projects["demomeals"]["private"])
        client.calls.clear()
        reconcile(client, projects, cache, lambda *_: None)
        self.assertEqual(len(client.calls), 2)
        client.items = [repo(name="MealsNew"), repo(2)]
        projects, cache, counts = reconcile(client, projects, cache, lambda *_: None)
        self.assertEqual(counts["renamed"], 1)
        self.assertEqual(projects["demomeals"]["repository"], "sample_apps/MealsNew")
        self.assertEqual(projects["gh-2"]["id"], 2)
        client.items = [repo(2, fork=True)]
        result, _, counts = reconcile(client, projects, cache, lambda *_: None)
        self.assertEqual(counts["missing"], 2)
        self.assertFalse(result["demomeals"]["available"])

    def test_pure_dart_and_package(self):
        client = Fake([repo()])
        with patch.object(client, "api", side_effect=[{"login":"sample_apps"}, [repo()],
                {"truncated":False,"tree":[{"path":"pubspec.yaml","type":"blob","sha":"b"*40}]},
                {"encoding":"base64","sha":"b"*40,"content":"bmFtZTogZGFydA=="}]):
            self.assertFalse(reconcile(client, {}, {}, lambda *_:None)[0])
        from scripts.github_catalog import inspect_flutter
        content = base64.b64encode(b"name: plugin\ndependencies: {flutter: {sdk: flutter}}").decode()
        with patch.object(client, "api", side_effect=[
                {"truncated":False,"tree":[{"path":"pubspec.yaml","type":"blob","sha":"a"*40}]},
                {"encoding":"base64","sha":"a"*40,"content":content}]):
            self.assertEqual(inspect_flutter(client, repo())["type"], "flutter-package")

    def test_device_interval_and_expiry(self):
        with patch("scripts.github_api.time.monotonic") as clock, patch("scripts.github_api.fetch") as fetch:
            clock.return_value = 0
            fetch.side_effect = [dict(verification_uri=DEVICE_URL, user_code="ABCD-EFGH",
                                 device_code="private", interval=5, expires_in=40),
                                 dict(error="slow_down"), dict(access_token="secret")]
            flow = Device("Iv1.demoapp")
            self.assertIsNone(flow.poll())
            clock.return_value = 5
            self.assertIsNone(flow.poll())
            clock.return_value = 10
            self.assertIsNone(flow.poll())
            clock.return_value = 15
            self.assertEqual(flow.poll(), "secret")
            clock.return_value = 41
            with self.assertRaises(Problem):
                flow.poll()

    def test_persist_and_keep_last_complete_catalog(self):
        with tempfile.TemporaryDirectory() as tmp:
            store = Store(Path(tmp), Path(tmp))
            sync = DesktopGithub(store)
            client = Fake([repo(923456789, "Brand-New")])
            sync.save(mode="cli", auto=True)
            with patch.object(sync, "client", return_value=client):
                sync.on_login()
                sync.thread.join(5)
                sync.collect()
                self.assertEqual(sync.data["history"][0]["status"], "ok")
                self.assertIn("brand-new", store.projects)
                store.board.change({"project":"brand-new","title":"Test"})
                client.failure = "limited"
                client.items[0]["pushed_at"] = "tomorrow"
                sync.start()
                sync.thread.join(5)
                sync.collect()
                self.assertEqual(sync.data["history"][0]["status"], "limited")
            restored = DesktopGithub(Store(Path(tmp), Path(tmp)))
            self.assertTrue(restored.data["projects"]["brand-new"]["available"])
            self.assertEqual(restored.store.board.list()[0]["title"], "Test")

    def test_no_tokens_in_catalog_or_status(self):
        with tempfile.TemporaryDirectory() as tmp:
            sync = DesktopGithub(Store(Path(tmp), Path(tmp)))
            with patch("scripts.desktop_github.Device") as device, patch.object(sync.vault,"token") as vault, \
                    patch("scripts.desktop_github.Client") as client, patch.object(sync, "start"):
                device.return_value.code = "ABCD-EFGH"
                device.return_value.interval = 5
                device.return_value.poll.return_value = "secret-value"
                sync.handle({"action":"begin","client":"Iv1.demoapp"},3)
                with self.assertRaises(Problem):
                    sync.handle({"action":"poll"},4)
                result = sync.handle({"action":"poll"},3)
                client.return_value.verify.assert_called_once()
                vault.assert_called_once_with("save","secret-value")
                self.assertNotIn("secret-value", str(result)+sync.path.read_text())
                sync.handle({"action":"disconnect"},3)
                vault.assert_called_with("delete")

    def test_catalog_requires_admin(self):
        with tempfile.TemporaryDirectory() as tmp:
            store = Store(Path(tmp), Path(tmp))
            user = session(store)
            self.assertEqual(user.dispatch("catalog",'{"action":"status"}')["status"],401)
            with store.access.transaction() as db:
                store.access.save_user(db, dict(name="owner", password="locally-tested-pass",
                    role="admin", projects=[], enabled=True),True)
                store.access.save_user(db, dict(name="tester", password="locally-tested-pass",
                    role="viewer", projects=[], enabled=True),True)
            user.dispatch("login", '{"name":"tester","password":"locally-tested-pass"}')
            self.assertEqual(user.dispatch("catalog",'{"action":"sync"}')["status"],403)

    def test_bad_cache_does_not_block_local_login(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)
            (path / "github-catalog.json").write_text("{")
            sync = DesktopGithub(Store(path, path))
            self.assertEqual(sync.data["mode"], "off")
            self.assertEqual(sync.data["history"][0]["status"], "damaged")
            self.assertEqual(next(path.glob("github-damaged-*")).read_text(), "{")

    def test_cancel_discards_finished_scan_before_publication(self):
        with tempfile.TemporaryDirectory() as tmp:
            sync = DesktopGithub(Store(Path(tmp), Path(tmp)))
            with patch.object(sync, "client", return_value=Fake([repo(1, "New")])):
                sync.start()
                sync.thread.join(5)
                sync.cancel.set()
                sync.collect()
            self.assertEqual(sync.data["history"][0]["status"], "cancelled")
            self.assertNotIn("new", sync.store.projects)

    def test_any_account_owns_only_its_own_repositories(self):
        with patch.object(Client, "api", return_value={"login":"Other"}):
            self.assertEqual(Client().verify(), "other")
        for login in (None, "", "../other", "a/b"):
            with patch.object(Client, "api", return_value={"login":login}):
                with self.assertRaisesRegex(Problem, "owner"):
                    Client().verify()
