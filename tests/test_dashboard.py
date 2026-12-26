import json
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
from unittest import TestCase
from urllib.error import HTTPError
from urllib.request import Request, urlopen

import yaml
from scripts.dashboard import Store, ThreadingHTTPServer, handler, ROOT


class DashboardTests(TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.web = self.root / "web"
        self.web.mkdir()
        (self.web / "index.html").write_text("ok")
        self.store = Store(self.root, self.root / "runs")
        server = ThreadingHTTPServer(("127.0.0.1", 0), None)
        port = server.server_port
        server.RequestHandlerClass = handler(self.store, self.web, port)
        self.base = f"http://127.0.0.1:{port}"
        Thread(target=server.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        self.store.access.bootstrap("admin", "local-test-password")
        self.cookie = self.login("admin")

    def login(self, name):
        request = Request(self.base + "/api/login",
                          data=json.dumps(dict(name=name, password="local-test-password")).encode(),
                          headers={"Origin": self.base, "Content-Type": "application/json"})
        with urlopen(request, timeout=5) as resp:
            cookie = resp.headers["Set-Cookie"]
            self.assertIn("HttpOnly", cookie)
            self.assertIn("SameSite=Strict", cookie)
            return cookie.split(";")[0]

    def fetch(self, path, body=None, origin=None):
        data = None if body is None else json.dumps(body).encode()
        headers = {"Cookie": self.cookie, "Content-Type": "application/json", "Origin": origin or self.base}
        with urlopen(Request(self.base + path, data=data, headers=headers), timeout=3) as response:
            return response.read()

    def test_github_boundary(self):
        from unittest.mock import patch
        with patch.dict("os.environ", {"FACTORY_GITHUB": "softwarefactory"}):
            self.store.github = Store(self.root, self.root / "runs").github
        with patch("scripts.github_view.read_repository", return_value={"pulls": []}) as reader:
            payload = {"project": "softwarefactory"}
            with self.assertRaises(HTTPError) as error:
                self.fetch("/api/github", payload, "https://example.org")
            self.assertEqual(error.exception.code, 403)
            with self.assertRaises(HTTPError) as error:
                self.fetch("/api/github", {**payload, "query": "other"})
            self.assertEqual(error.exception.code, 400)
            blocked = self.fetch("/api/github", {"project": "demobutton"})
            self.assertEqual(json.loads(blocked)["status"], "disabled")
            self.fetch("/api/snapshot")
            reader.assert_not_called()
            self.assertEqual(json.loads(self.fetch("/api/github", payload))["status"], "ok")
            reader.assert_called_once_with("jonasermert/softwarefactory")

    def test_analytics_endpoint(self):
        filters = {"unit": "week", "project": None}
        result = json.loads(self.fetch("/api/analytics", filters))
        self.assertEqual(len(result["report"]["timeline"]), 12)
        self.assertIn("EURMicros", result["csv"])
        for bad in [{"unit": "day"}, {**filters, "project": "../"}, {**filters, "unit": "x"}]:
            with self.assertRaises(HTTPError) as error:
                self.fetch("/api/analytics", bad)
            self.assertEqual(error.exception.code, 400)

    def user(self, role):
        self.fetch("/api/account", dict(action="create", name=role, role=role, enabled=True,
                   projects=["softwarefactory"], password="local-test-password"))
        return self.login(role)

    def rejected(self, path, body=None, code=403):
        with self.assertRaises(HTTPError) as error:
            self.fetch("/api/" + path, body)
        self.assertEqual(error.exception.code, code)

    def test_login_required_and_logout(self):
        self.fetch("/api/account", {"action": "logout"})
        self.rejected("snapshot", code=401)
        self.cookie = ""
        self.rejected("snapshot", code=401)
        self.rejected("tasks", {}, 401)
        self.assertEqual(json.loads(self.fetch("/api/health"))["status"], "ok")

    def test_viewer_scope(self):
        from datetime import datetime, timezone
        runs = self.root / "runs"
        runs.mkdir()
        for key in ["softwarefactory", "demobutton"]:
            (runs / (key+".json")).write_text(json.dumps(dict(project=key, status="passed",
                 recordedAt=datetime.now(timezone.utc).isoformat())))
            self.fetch("/api/tasks", dict(project=key, title="Test"))
        self.cookie = self.user("viewer")
        snap = json.loads(self.fetch("/api/snapshot"))
        for key in ("tasks", "runs", "projects"):
            self.assertEqual(len(snap[key]), 1)
        self.rejected("tasks", dict(project="softwarefactory", title="Test"))
        self.rejected("account", dict(action="create"))
        self.rejected("github", dict(project="demobutton"))
        self.rejected("analytics", dict(project="demobutton", unit="day"))
        report = self.fetch("/api/analytics", dict(project=None, unit="day"))
        self.assertNotIn(b"demobutton", report)
        self.assertEqual(json.loads(report)["report"]["total"]["runs"], 1)

    def test_roles_and_task_audit(self):
        admin = self.cookie
        dev, operator = self.user("developer"), self.user("operator")
        self.fetch("/api/tasks", dict(project="demobutton", title="Private"))
        self.cookie = dev
        self.rejected("tasks", dict(id=1, revision=1, comment="x"))
        self.rejected("tasks", {"id": 1, "from": "todo", "state": "done"})
        self.fetch("/api/tasks", dict(project="softwarefactory", title="Public"))
        change = dict(id=2, revision=1, patch={"archived": True})
        self.rejected("tasks", change)
        self.cookie = operator
        self.fetch("/api/tasks", change)
        self.cookie = admin
        audit = json.loads(self.fetch("/api/account", dict(action="list")))["audit"]
        self.assertEqual((audit[0]["actor"], audit[0]["action"]), ("operator", "task.archived"))

    def test_disable_and_sessions(self):
        admin = self.cookie
        self.cookie = self.user("developer")
        info = json.loads(self.fetch("/api/account", dict(action="list")))
        self.assertNotIn("audit", info)
        self.assertEqual(len(info["sessions"]), 1)
        self.rejected("account", dict(action="revoke", sid=1))
        self.cookie, old = admin, self.cookie
        self.fetch("/api/account", dict(action="update", name="developer", enabled=False,
                   role="viewer", projects=[]))
        self.cookie = old
        self.rejected("snapshot", code=401)
        self.rejected("login", dict(name="developer", password="local-test-password"), 401)

    def test_profile_and_password(self):
        other = self.login("admin")
        result = self.fetch("/api/account", dict(action="profile", display="Test Name"))
        self.assertNotIn(b"verifier", result)
        self.assertNotIn(b"local-test-password", result)
        self.assertIn(b"Test Name", result)
        self.rejected("account", dict(action="update", name="admin"))
        self.rejected("account", dict(action="password", old="wrong", password="new-test-password"))
        self.fetch("/api/account", dict(action="password", old="local-test-password",
                   password="new-test-password"))
        self.rejected("snapshot", code=401)
        self.cookie = other
        self.rejected("snapshot", code=401)
        self.fetch("/api/login", dict(name="admin", password="new-test-password"))

    def test_expiry_and_limit(self):
        with self.store.access.transaction() as db:
            db.execute("UPDATE sessions SET expires=0")
        self.rejected("snapshot", code=401)
        for _ in range(5):
            self.rejected("login", dict(name="admin", password="incorrect"), 401)
        self.rejected("login", dict(name="admin", password="incorrect"), 429)

    def test_bootstrap_and_session_binding(self):
        with self.assertRaises(ValueError):
            self.store.access.bootstrap("second", "another-test-password")
        with self.assertRaises(HTTPError) as err:
            urlopen(Request(self.base + "/api/snapshot", headers={
                "Cookie": self.cookie, "X-Factory-Session": "different"}), timeout=3)
        self.assertEqual(err.exception.code, 401)
        second = self.login("admin")
        self.fetch("/api/account", dict(action="revoke", sid=2))
        self.cookie = second
        self.rejected("snapshot", code=401)

    def test_knowledge_scope(self):
        from unittest.mock import patch
        self.cookie = self.user("viewer")
        request = dict(project="softwarefactory", query="Login", mode="hybrid")
        with patch("scripts.dashboard.search", return_value={"status": "ready", "hits": []}) as lookup:
            self.store.shared = {"demobutton"}
            self.rejected("knowledge", {**request, "project": "demobutton"})
            self.rejected("knowledge", {**request, "path": "/tmp"}, 400)
            self.assertEqual(json.loads(self.fetch("/api/knowledge", request))["status"], "disabled")
            lookup.assert_not_called()
            self.store.shared.add("softwarefactory")
            self.fetch("/api/knowledge", request)
            lookup.assert_called_once_with(self.root, "softwarefactory", "Login", "hybrid")

    def test_pilot_visibility(self):
        from scripts.pilot import refresh
        manifest = ROOT / "campaigns/regression-pilot.yaml"
        refresh(self.store.access, manifest, lambda item: {})
        result = json.loads(self.fetch("/api/pilots", {"action": "list"}))
        self.assertEqual(len(result["projects"]), 2)
        self.cookie = self.user("viewer")
        self.rejected("pilots", {"action": "list"})

    def test_dashboard(self):
        self.assertEqual(self.fetch("/"), b"ok")
        self.assertEqual(json.loads(self.fetch("/api/health"))["status"], "ok")
        data = json.loads(self.fetch("/api/snapshot"))
        self.assertEqual(len(data["agents"]), 16)
        self.assertEqual({p["key"] for p in data["projects"]}, set(self.store.projects))
        self.assertTrue({"demonested", "demomeals", "demobooks"} <= set(self.store.projects))

    def test_persistent_and_stale(self):
        self.fetch("/api/tasks", {"project": "softwarefactory", "title": "Check"})
        update = {"id": 1, "from": "todo", "state": "done"}
        self.fetch("/api/tasks", update)
        with self.assertRaises(HTTPError) as error:
            self.fetch("/api/tasks", update)
        self.assertEqual(error.exception.code, 409)
        other = Store(self.root, self.root / "runs")
        self.assertEqual(other.snapshot()["tasks"][0]["state"], "done")

    def test_boundaries(self):
        for path, body, origin, status in (
            ("/api/tasks", {}, "https://example.org", 403),
            ("/api/tasks", {"project": "other", "title": "Check"}, None, 400),
            ("/api/tasks", {"project": "softwarefactory", "title": "  "}, None, 400),
            ("/%2e%2e/board.sqlite3", None, None, 404),
        ):
            with self.subTest(path=path, status=status):
                with self.assertRaises(HTTPError) as error:
                    self.fetch(path, body, origin)
                self.assertEqual(error.exception.code, status)

    def test_report_redaction(self):
        runs = self.root / "runs"
        runs.mkdir()
        (runs / "1.json").write_text(json.dumps({
            "project": "softwarefactory", "recordedAt": "2026-12-18T10:00:00Z",
            "status": "passed", "steps": [{"argv": ["/private/bin/python", "-m", "unittest"],
                                           "status": "passed"}], "secret": "sensitive"}))
        (runs / "2.json").write_text("incomplete")
        raw = self.fetch("/api/snapshot")
        self.assertNotIn(b"private", raw)
        self.assertNotIn(b"sensitive", raw)
        self.assertEqual(json.loads(raw)["runs"][0]["steps"][0]["name"], "unittest")

    def test_corrupt_step_and_timezone(self):
        runs = self.root / "runs"
        runs.mkdir()
        record = {"project": "demo", "recordedAt": "2026-12-18T12:15:00+02:00", "status": "blocked"}
        for n, argv in enumerate(({}, {"name": "bad"}, ["sensitive"])):
            (runs / f"{n}.json").write_text(json.dumps({**record, "steps": [
                {"status": "blocked", "argv": argv}]}))
        entries = self.store.snapshot()["runs"]
        self.assertEqual(len(entries), 1)
        self.assertEqual(entries[0]["recordedAt"], "2026-12-18 10:15:00 UTC")
        self.assertEqual(entries[0]["steps"][0]["name"], "check")

    def conditional(self, tag=""):
        request = Request(self.base + "/api/snapshot", headers={"Cookie": self.cookie, "If-None-Match": tag})
        try:
            with urlopen(request, timeout=3) as response:
                return response.status, response.headers["ETag"], response.read()
        except HTTPError as error:
            if error.code != 304:
                raise
            return error.code, error.headers["ETag"], error.read()

    def test_unchanged_response_and_board_change(self):
        code, tag, body = self.conditional()
        self.assertEqual(code, 200)
        self.assertTrue(body and tag)
        self.assertEqual(self.conditional(tag), (304, tag, b""))
        self.fetch("/api/tasks", {"project": "softwarefactory", "title": "Check"})
        code, updated, body = self.conditional(tag)
        self.assertEqual(code, 200)
        self.assertNotEqual(updated, tag)
        self.assertEqual(json.loads(body)["tasks"][0]["title"], "Check")

    def test_report_arrival_replacement_and_removal(self):
        _, old, _ = self.conditional()
        runs = self.root / "runs"
        runs.mkdir()
        record = {"project": "demo", "recordedAt": "2026-12-18T10:00:00Z", "status": "failed"}
        path = runs / "private-name.json"
        path.write_text(json.dumps(record))
        code, first, body = self.conditional(old)
        self.assertEqual(code, 200)
        self.assertNotIn(b"private-name", body)
        original = json.loads(body)["runs"][0]
        self.assertEqual(self.conditional(first)[0], 304)
        temp = runs / "next.tmp"
        temp.write_text(json.dumps(dict(record, status="passed")))
        temp.replace(path)
        code, second, body = self.conditional(first)
        self.assertEqual(code, 200)
        self.assertEqual(json.loads(body)["runs"][0]["runId"], original["runId"])
        path.unlink()
        self.assertEqual(self.conditional(second)[1], old)

    def test_same_second_runs_have_distinct_ids(self):
        runs = self.root / "runs"
        runs.mkdir()
        for name in ("a", "b"):
            (runs / (name + ".json")).write_text(json.dumps(
                dict(project="demo", status="passed", recordedAt="2026-12-18T12:00:00Z")))
        identities = {r["runId"] for r in self.store.snapshot()["runs"]}
        self.assertEqual(len(identities), 2)

    def test_cached_reads(self):
        from unittest.mock import patch
        with patch("scripts.dashboard.reports", return_value=[]) as loader:
            self.conditional()
            self.conditional()
            self.assertEqual(loader.call_count, 1)

    def test_compose(self):
        compose = yaml.safe_load((ROOT / "infrastructure/compose.yaml").read_text())
        dashboard = compose["services"]["dashboard"]
        self.assertEqual(dashboard["ports"], ["127.0.0.1:8765:8765"])
        self.assertTrue(dashboard["read_only"])
        self.assertIn("../.factory/runs:/reports:ro", dashboard["volumes"])
