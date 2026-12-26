from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
import json
from pathlib import Path
import sqlite3
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from scripts import issue_links
from scripts.access import Denied
from scripts.dashboard import Store, handler
from scripts.desktop import session
from scripts.desktop_storage import snapshot, manage
from scripts.github_view import GithubView, parse_repository

KEY = "softwarefactory"
REPO = "jonasermert/softwarefactory"
RID = json.loads((Path(__file__).parents[1] / "config/github_ids.json").read_text())[KEY]
USER = dict(role="developer", name="tester", sid=1, projects=[KEY])
PREVIEW = dict(project=KEY)
IMPORT = dict(**PREVIEW, action="importIssue", repositoryId=RID, number=78, title="Original", confirm=True)


def remote(name=REPO):
    node = dict(number=78, title="Original", state="OPEN", updatedAt="2026-01-01")
    repo = dict(nameWithOwner=name, databaseId=RID, isFork=False, defaultBranchRef=None,
                issues=dict(nodes=[node]), pullRequests=dict(nodes=[]))
    return dict(data=dict(repository=repo))


class IssueLinksTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.store = Store(root, root / "runs")
        self.store.github = GithubView(self.store.projects, [KEY])
        handler(self.store, root, 8765)
        self.addCleanup(self.store.overview.monitor.close)
        read = patch("scripts.github_view.read_repository", return_value=parse_repository(REPO, remote()))
        self.reader = read.start()
        self.addCleanup(read.stop)

    def call(self, data, actor=USER):
        return issue_links.handle(self.store, actor, data, lambda db: actor)

    def test_preview_confirmation_concurrency_and_rename(self):
        self.assertEqual(self.call(PREVIEW)["repositoryId"], RID)
        self.assertEqual(self.store.board.list(), [])
        with self.assertRaises(ValueError):
            self.call(dict(IMPORT, confirm=False))
        for changed in (dict(title="spoof"), dict(number=777), dict(repositoryId=55)):
            self.assertIn("error", self.call(dict(IMPORT, **changed)))
        self.assertEqual(self.store.board.list(), [])
        with ThreadPoolExecutor(max_workers=5) as pool:
            self.assertEqual(list(pool.map(self.call, [IMPORT]*5)), [dict(taskId=1)]*5)
        self.store.board.change(dict(id=1, revision=1, patch=dict(title="Local")))
        self.store.board.change(dict(id=1, revision=2, patch=dict(archived=True)))
        self.store.github.cache.clear()
        renamed = "jonasermert/FactoryNew"
        self.reader.return_value = parse_repository(REPO, remote(renamed))
        self.assertEqual(self.call(PREVIEW)["issues"][0]["taskId"], 1)
        self.assertEqual(self.call(IMPORT)["taskId"], 1)
        task, = self.store.board.list()
        self.assertEqual(task["issue"]["repository"], renamed)
        self.assertEqual(task["title"], "Local")
        self.assertTrue(task["archived"])
        self.assertEqual(len(task["events"]), 3)
        with closing(sqlite3.connect(self.store.db)) as db:
            self.assertEqual(db.execute("SELECT COUNT(*) FROM audit WHERE action='task.issue'").fetchone()[0], 1)

    def test_missing_access_stale_and_replaced_repository(self):
        actor = dict(USER, role="viewer")
        self.assertEqual(self.call(PREVIEW, actor)["status"], "ok")
        with self.assertRaises(Denied):
            self.call(IMPORT, actor)
        with self.assertRaises(Denied):
            self.call(IMPORT, dict(USER, projects=[]))
        self.assertIn("error", self.call(dict(IMPORT, project="demobutton")))
        self.call(IMPORT)
        with patch("scripts.github_view.monotonic", return_value=10**14):
            self.reader.side_effect = TimeoutError("private")
            self.assertEqual(self.call(PREVIEW)["status"], "stale")
            self.assertIn("error", self.call(IMPORT))
        self.assertTrue(self.store.board.list()[0]["issue"]["stale"])
        self.store.github.cache.clear()
        self.reader.side_effect = None
        self.reader.return_value["repositoryId"] = 55
        self.assertEqual(self.call(PREVIEW)["status"], "unavailable")
        self.assertIn("error", self.call(dict(IMPORT, repositoryId=55)))
        self.assertEqual(len(self.store.board.list()), 1)

    def test_restore_with_and_without_links(self):
        self.store.access.bootstrap("admin", "test-only-password")
        self.store.board.change(dict(project=KEY, title="local"))
        old = snapshot(self.store.db, "manual")
        path = self.store.state / "backups" / old
        path.with_suffix(".sha256").unlink()
        with closing(sqlite3.connect(path)) as db, db:
            db.execute("DROP TABLE issue_links")
        self.call(IMPORT)
        saved = snapshot(self.store.db, "manual")
        for file in (old, saved):
            with self.store.access.transaction() as db:
                manage(self.store, db, dict(role="admin", name="admin"),
                       dict(action="restore", confirm=True, file=file))
            if file == old:
                self.assertNotIn("issue", self.store.board.list()[0])
        self.assertEqual(self.call(IMPORT)["taskId"], 2)
        self.assertEqual(len(self.store.board.list()), 2)

    def test_desktop_catalog_and_viewer_scope(self):
        client = session(self.store)
        self.addCleanup(client.close)
        catalog = self.store.overview.catalog
        catalog.data["mode"] = "cli"
        password = "test-only-password"
        def send(route, **body):
            return client.dispatch(route, json.dumps(body))
        send("setup", name="admin", password=password)
        with patch.object(catalog, "client") as github:
            github.return_value.api.return_value = remote()
            self.assertEqual(send("github", **IMPORT)["body"], {"taskId":1})
            send("account", action="create", name="tester", role="viewer", projects=[KEY],
                 password=password, enabled=True)
            send("account", action="logout")
            send("login", name="tester", password=password)
            self.assertEqual(send("github", **PREVIEW)["body"]["issues"][0]["taskId"], 1)
            self.assertEqual(send("github", **IMPORT)["status"], 403)
            self.assertEqual(send("github", project="demobooks")["status"], 403)
            github.return_value.api.side_effect = OSError("private")
            self.assertEqual(send("github", **PREVIEW)["body"]["status"], "stale")
            self.assertNotIn("mutation", github.return_value.api.call_args.args[1]["query"])
