import json
from pathlib import Path
import tempfile
from threading import Thread
import unittest
from urllib.error import HTTPError
from urllib.request import Request
from http.cookiejar import CookieJar
from urllib.request import build_opener, HTTPCookieProcessor

from scripts.dashboard import Store, ThreadingHTTPServer, handler
from scripts.desktop import session
from scripts.first_run import guide, seed


class FirstRunTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "demo"
        self.credentials = json.dumps(dict(name="admin", password="only-a-test-fixture"))

    def test_seed_and_reopen(self):
        seed(self.root)
        with self.assertRaises(FileExistsError):
            seed(self.root)
        store = Store(self.root, self.root / "runs")
        client = session(store)
        self.addCleanup(client.close)
        self.assertEqual(client.dispatch("snapshot", "")["body"], dict(error="setup", localTools=True))
        self.assertEqual(client.dispatch("setup", self.credentials)["status"], 200)
        after = client.dispatch("snapshot", "")["body"]
        self.assertEqual(len(after["tasks"]), 2)
        self.assertEqual(after["firstRun"], "order")
        self.assertEqual(guide(Store(self.root, self.root / "runs").board.list()), "order")

    def test_unavailable_target_creates_no_profile(self):
        with self.assertRaises(ValueError):
            seed(self.root, "not-a-registered-project")
        self.assertFalse(self.root.exists())

    def test_target_is_selected_explicitly(self):
        from scripts.projects import registry
        target = next(k for k,v in registry().items() if v["type"]=="flutter-app"
                      and v.get("available", True) and "focused_tests" not in v)
        seed(self.root, target)
        rows = Store(self.root, self.root / "runs").board.list()
        self.assertEqual({row["project"] for row in rows}, {target})

    def test_default_is_neutral(self):
        seed(self.root)
        rows = Store(self.root, self.root / "runs").board.list()
        self.assertEqual({row["project"] for row in rows}, {"softwarefactory"})

    def test_empty_web_account(self):
        store = Store(self.root, self.root / "runs")
        server = ThreadingHTTPServer(("127.0.0.1", 0), handler(store, self.root, 0))
        port = server.server_port
        server.RequestHandlerClass = handler(store, self.root, port)
        self.addCleanup(store.overview.monitor.close)
        self.addCleanup(store.terminal.close)
        self.addCleanup(server.server_close)
        Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.shutdown)
        base = f"http://127.0.0.1:{port}"
        browser = build_opener(HTTPCookieProcessor(CookieJar()))
        with self.assertRaises(HTTPError) as failure:
            browser.open(base + "/api/snapshot", timeout=5)
        with failure.exception as response:
            self.assertEqual(response.code, 401)
            self.assertEqual(json.load(response), dict(error="setup", localTools=store.overview.tools))
        store.access.bootstrap(**json.loads(self.credentials))
        req = Request(base + "/api/login", data=self.credentials.encode(),
                      headers={"Content-Type": "application/json", "Origin": base})
        with browser.open(req, timeout=5) as response:
            sid = json.load(response)["sid"]
        req = Request(base + "/api/snapshot", headers={"X-Factory-Session": str(sid)})
        with browser.open(req, timeout=5) as response:
            self.assertEqual(json.load(response)["firstRun"], "task")
        store.board.change(dict(project="softwarefactory", title="Probe"))
        with browser.open(req, timeout=5) as response:
            self.assertEqual(json.load(response)["firstRun"], "order")

    def test_done_or_archived_and_existing_order(self):
        self.assertEqual(guide([dict(archived=True), dict(state="done")]), "task")
        self.assertIsNone(guide([dict(order=dict(version=1))]))
