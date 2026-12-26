import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from threading import Thread
from unittest.mock import patch
from urllib.request import Request, urlopen


from scripts import work_orders
from scripts.dashboard import Store, ThreadingHTTPServer, handler
from scripts.desktop import session
from scripts.desktop_storage import manage, snapshot

KEY = "softwarefactory"


class OrderTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.store = Store(self.root, self.root / "runs")
        self.client = session(self.store)
        self.addCleanup(self.client.close)
        self.password = "local-test-password"
        self.send("setup",name="admin",password=self.password)
        self.task = self.store.board.change(dict(project=KEY,title="Do not run $(touch nope)",description="Local"))
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.git("init","-b","main")
        self.git("remote","add","origin","https://github.com/jonasermert/softwarefactory.git")
        self.commit()
        self.store.overview.links.save({KEY:str(self.repo)})
        self.fields = dict(issue="82",goal="Test",scope="Board",criteria="Visible",limits="No release",tests="Unit")

    def git(self,*args):
        subprocess.run(["git",*args],cwd=self.repo,check=True,capture_output=True)

    def commit(self):
        self.git("-c","user.name=Test","-c","user.email=test@example.invalid","commit","--allow-empty","-m","fixture")

    def send(self,path,status=200,**body):
        result=self.client.dispatch(path,json.dumps(body))
        self.assertEqual(status,result["status"],result["body"].get("error"))
        return result["body"]

    def order(self,action="orderPreview",**kwargs):
        return self.send("overview",**dict(dict(project=KEY,task=self.task,revision=1,action=action),**kwargs))

    def export(self,revision=1):
        info=self.order(fields=self.fields,revision=revision)
        self.assertEqual(info["errors"],[])
        return self.order("orderExport",fields=self.fields,revision=revision,preview=info["document"]["sha256"])["document"]

    def test_revision_diff_cli_and_restore(self):
        first=self.export()
        self.assertEqual(first,self.export())
        self.fields["tests"]="Unit and UI"
        self.assertEqual(self.order(fields=self.fields)["changes"],[dict(label="Required tests",before="Unit",after="Unit and UI")])
        second=self.export()
        self.assertEqual(second["version"],2)
        self.assertEqual(self.order("orderRead",version=1)["document"],first)
        task=self.store.board.list()[0]
        self.assertEqual(task["order"]["sha256"],second["sha256"])
        self.assertEqual(len([e for e in task["events"] if e["kind"]=="order"]),2)
        file=self.root/"order.json"
        def read(doc):
            file.write_text(json.dumps(doc))
            return subprocess.run([sys.executable,"-m","scripts.work_orders","read",str(file),"--board"],
                                  env=dict(os.environ,FACTORY_STATE=str(self.root)),capture_output=True)
        self.assertEqual(json.loads(read(first).stdout),first)
        self.assertNotEqual(read(dict(first,goal="changed")).returncode,0)
        foreign=dict(first,project="unknown")
        foreign.pop("sha256")
        foreign["sha256"]=work_orders.digest(foreign)
        with self.assertRaises(ValueError):
            work_orders.verify(foreign,self.store.projects)
        saved=snapshot(self.store.db,"manual")
        self.fields["goal"]="v3"
        self.export()
        with self.store.access.transaction() as db:
            manage(self.store,db,dict(name="admin",role="admin"),dict(action="restore",confirm=True,file=saved))
        self.assertEqual(self.store.board.list()[0]["order"]["version"],2)

    def test_missing_fields_blockers_and_missing_checkout(self):
        initial=self.order()
        self.assertEqual(initial["document"]["scope"],"Local")
        self.assertIn("Acceptance criteria",str(initial["errors"]))
        bad=dict(self.fields,criteria=" ")
        draft=self.order(fields=bad)
        self.assertIn("error",self.order("orderExport",fields=bad,preview=draft["document"]["sha256"]))
        self.git("remote","set-url","origin","https://github.com/sample_apps/other.git")
        self.assertIn("Checkout",str(self.order(fields=self.fields)["errors"]))
        blocker=self.store.board.change(dict(project=KEY,title="Blocked",dependsOn=[self.task]))
        self.assertIn("Blocked",str(self.order(task=blocker,fields=self.fields)["errors"]))
        self.assertTrue(all("order" not in t for t in self.store.board.list()))

    def test_changed_card_and_head(self):
        preview=self.order(fields=self.fields)["document"]["sha256"]
        self.commit()
        self.assertIn("error",self.order("orderExport",fields=self.fields,preview=preview))
        self.export()
        self.store.board.change(dict(id=self.task,revision=1,patch=dict(title="New")))
        self.assertIn("error",self.order(fields=self.fields))
        self.assertIn("Title of the Card",str(self.order(revision=2)["changes"]))
        self.assertEqual(self.export(2)["taskRevision"],2)

    def test_desktop_cli_link_and_flutter_manifest(self):
        self.store.overview.links.save({})
        self.assertIn("Checkout", str(self.order(fields=self.fields)["errors"]))
        (self.root / "projects.json").write_text(json.dumps({KEY: str(self.repo)}))
        self.assertEqual(self.export()["version"], 1)
        self.git("remote", "set-url", "origin", "https://github.com/sample_apps/demonested.git")
        self.store.overview.links.save({"demonested": str(self.repo)})
        task = self.store.board.change(dict(project="demonested", title="Flutter"))
        self.assertIn("Checkout", str(self.order(project="demonested", task=task)["errors"]))
        app = self.repo / "app"
        app.mkdir()
        (app / "pubspec.yaml").write_text(json.dumps({"name": "demonested", "dependencies": {"flutter": {"sdk": "flutter"}}}))
        info = self.order(project="demonested", task=task, fields=self.fields)
        self.assertEqual(info["errors"], [])

    def test_source_and_permissions(self):
        linked=self.store.board.change(dict(project=KEY,title="Linked"),issue=(
            1000000001,78,"jonasermert/softwarefactory","2026-01-01T10:00:00+00:00"))
        self.assertEqual(self.order(task=linked)["document"]["issue"],"78")
        self.assertIn("Source issue",str(self.order(task=linked,fields=self.fields)["errors"]))
        self.export()
        self.send("account",action="create",name="reader",password=self.password,enabled=True,
                  role="viewer",projects=[KEY])
        self.send("account",action="logout")
        self.send("login",name="reader",password=self.password)
        self.order(status=403)
        self.order("orderRead",version=1)
        self.order("orderRead",version=1,project="demobooks",status=403)

    def test_plan_matches_cli_and_keeps_saved_version(self):
        doc = self.export()
        self.fields["scope"] = "README.md"
        self.export()
        old = self.order("orderRead", version=1)
        file = self.root / "order.json"
        file.write_text(json.dumps(doc))
        result = subprocess.check_output(
            [sys.executable, "-m", "scripts.work_orders", "plan", str(file), "--board"],
            env=dict(os.environ, FACTORY_STATE=str(self.root)))
        self.assertEqual(json.loads(result), {k: old[k] for k in ("plan", "missingSdks")})
        web = Store(self.root, self.root / "runs")
        with ThreadingHTTPServer(("127.0.0.1", 0), None) as server:
            server.RequestHandlerClass = handler(web, self.root, server.server_port)
            base = f"http://127.0.0.1:{server.server_port}"
            headers = {"Origin": base, "Content-Type": "application/json"}
            Thread(target=server.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True).start()
            try:
                def post(path, **body):
                    return urlopen(Request(base + "/api/" + path, json.dumps(body).encode(), headers), timeout=5)
                with post("login", name="admin", password=self.password) as response:
                    headers["Cookie"] = response.headers["Set-Cookie"].split(";")[0]
                with post("overview", action="orderRead", project=KEY, task=self.task, version=1) as response:
                    self.assertEqual(json.load(response)["plan"], old["plan"])
            finally:
                server.shutdown()
        self.assertEqual(old["plan"]["order"]["sha256"], doc["sha256"])
        self.assertNotEqual(old["plan"]["workers"], self.order("orderRead", version=2)["plan"]["workers"])

    def test_four_routes_without_execution_or_target_changes(self):
        doc = self.export()
        def snapshot_files():
            return {p: p.read_bytes() for p in self.repo.rglob("*") if p.is_file()}
        before = snapshot_files()
        for key, scope, worker, expected in [
            ("demobutton", "README.md", "writer", "Markdown and Links"),
            ("demobutton", "Widget lib/main.dart", "flutter-builder", "example · flutter test"),
            ("dart-fixture", "lib/main.dart", "dart-builder", "dart analyze"),
            (KEY, "Login and permissions", "security", "Safety assessment"),
        ]:
            with self.subTest(key=key, scope=scope):
                profile = self.store.projects.get(key, dict(type="dart-package", scope="Local",
                    name="fixture", repository="sample_apps/DartFixture"))
                item = dict(doc, project=key, repository=profile["repository"], scope=scope)
                item.pop("sha256")
                item["sha256"] = work_orders.digest(item)
                work_orders.verify(item, {key: profile})
                def run():
                    return work_orders.simulation(item, profile)
                with patch("subprocess.Popen", side_effect=AssertionError), patch(
                        "socket.socket", side_effect=AssertionError), patch("shutil.which", return_value=None):
                    result = run()
                    plan = result["plan"]
                    self.assertEqual(result["missingSdks"], plan["requiredSdks"])
                    self.assertEqual(bool(plan["requiredSdks"]), key != KEY and worker != "writer")
                    self.assertFalse(plan["approved"])
                    self.assertIn(worker, [w["name"] for w in plan["workers"]])
                    self.assertIn(expected, str(plan["checks"]))
                    self.assertTrue(all(i["reason"] for i in plan["workers"] + plan["checks"]))
                    self.assertEqual(plan["profile"]["sha256"], work_orders.digest(
                        {k: v for k, v in profile.items() if k != "id"}))
                    self.assertEqual(snapshot_files(), before)
                with patch("shutil.which", return_value="installed"):
                    self.assertEqual(run(), dict(plan=plan, missingSdks=[]))

    def test_plan_conflicts(self):
        self.fields.update(scope="README.md", tests="flutter test")
        self.export()
        self.assertIn("SDK", str(self.order("orderRead", version=1)["plan"]["conflicts"]))
        self.fields.update(scope="Markdown only and lib/main.dart", tests="Unit")
        self.export()
        self.assertIn("code changes", str(self.order("orderRead", version=2)["plan"]["conflicts"]))

    def reviewer(self, role="operator", projects=None):
        self.send("account", action="create", name="reviewer", password=self.password, enabled=True,
                  role=role, projects=[KEY] if projects is None else projects)
        self.send("account", action="logout")
        self.send("login", name="reviewer", password=self.password)

    def center(self):
        return self.send("overview", action="approvals")["items"]

    def vote(self, row, status=200, **changes):
        request = dict(action="decide", task=self.task, project=KEY, stage=row["stage"],
                       token=row["token"], verdict="approve", reason="Verified", evidence="")
        return self.send("overview", status=status, **{**request, **changes})

    def test_two_accounts_evidence_audit_and_backup(self):
        first = self.export()
        own = self.center()[0]
        self.assertFalse(own["canDecide"])
        self.vote(own, status=403)
        self.reviewer()
        spec = self.center()[0]
        self.assertTrue(spec["canDecide"])
        self.vote(spec, status=400, reason="  ")
        self.vote(spec)
        self.vote(spec, status=409)
        review = self.center()[0]
        self.assertEqual(review["stage"], "review")
        self.vote(review, status=400)
        self.vote(review, evidence="Unit suite passed")
        self.assertEqual(self.center()[0]["status"], "approve")
        with self.store.access.transaction() as db:
            rows = db.execute("SELECT target FROM audit WHERE action LIKE 'order.%'").fetchall()
            self.assertEqual(len(rows), 2)
            self.assertIn(first["commit"], rows[0][0])
            self.assertIn(first["sha256"], rows[0][0])
        saved = snapshot(self.store.db, "manual")
        self.commit()
        self.assertEqual(self.center()[0]["status"], "stale")
        self.export()
        new = self.center()[0]
        self.assertEqual(new["stage"], "spec")
        self.assertEqual(len(new["history"]), 2)
        self.assertFalse(new["canDecide"])
        with self.store.access.transaction() as db:
            manage(self.store, db, dict(name="admin", role="admin"), dict(action="restore", confirm=True, file=saved))
        self.send("login", name="reviewer", password=self.password)
        self.assertEqual(self.center()[0]["history"][0]["evidence"], "Unit suite passed")

    def test_new_spec_changed_head_and_card_reject_old_tokens(self):
        self.export()
        self.reviewer()
        first = self.center()[0]
        self.vote(first, verdict="revise")
        self.fields["criteria"] = "Specification"
        self.export()
        second = self.center()[0]
        self.assertEqual(second["status"], "pending")
        self.assertEqual(second["changes"][0]["after"], "Specification")
        self.vote(first, status=409)
        self.send("account", action="logout")
        self.send("login", name="admin", password=self.password)
        self.commit()
        self.vote(second, status=409)
        self.export()
        self.send("account", action="logout")
        self.send("login", name="reviewer", password=self.password)
        third = self.center()[0]
        self.store.board.change(dict(id=self.task,revision=1,patch=dict(title="Changed")))
        self.vote(third, status=409)
        self.assertEqual(self.center()[0]["status"], "stale")

    def test_concurrent_decisions(self):
        from concurrent.futures import ThreadPoolExecutor
        from threading import Barrier
        from scripts import approvals
        self.export()
        self.reviewer()
        row = self.center()[0]
        token, _ = self.store.access.login(dict(name="reviewer", password=self.password))
        def identity(db):
            return self.store.access.current(db, token)
        with self.store.access.transaction() as db:
            user = identity(db)
        ready = Barrier(2)
        def submit(verdict):
            ready.wait(timeout=5)
            try:
                approvals.handle(self.store, user, dict(action="decide", task=self.task, project=KEY,
                    stage="spec", token=row["token"], verdict=verdict, reason="Reason", evidence=""), identity)
                return 200
            except work_orders.Denied as exc:
                return exc.status
        with ThreadPoolExecutor(2) as pool:
            self.assertEqual(sorted(pool.map(submit, ["stop", "approve"])), [200, 409])
        self.assertEqual(len(self.center()[0]["history"]), 1)

    def test_developer_cannot_decide(self):
        self.export()
        self.reviewer("developer")
        self.vote(self.center()[0], status=403)

    def test_no_project_no_order(self):
        self.export()
        row = self.center()[0]
        self.reviewer(projects=[])
        self.assertEqual(self.center(), [])
        self.vote(row, status=403)

    def test_existing_pilot_decision_remains_readable_and_separate(self):
        import time
        from scripts import pilot
        self.export()
        doc = self.center()[0]["document"]
        state = dict(id="existing", contract="Pilot", checked=int(time.time()), binding="fixture",
                     projects=[dict(project=KEY, after=[], spec=doc["commit"], head=doc["commit"],
                                    status="spec-only")])
        with self.store.access.transaction() as db:
            pilot.tables(db)
            db.execute("INSERT INTO pilot_state VALUES(1,?)", (json.dumps(state),))
        before = self.send("pilots", action="list")
        self.send("pilots", project=KEY, action="spec", verdict="approve", reason="Pilot tested",
                  revision=before["revision"])
        self.assertEqual(self.center()[0]["status"], "pending")
        self.reviewer()
        self.vote(self.center()[0], verdict="stop")
        self.assertEqual(self.center()[0]["status"], "stop")
        legacy = self.send("pilots", action="list")["projects"][0]
        self.assertEqual(legacy["specDecision"]["reason"], "Pilot tested")

    def test_renamed_author_and_self_review_are_denied(self):
        self.export()
        self.store.access.rename_admin("admin", "author")
        self.send("login", name="author", password=self.password)
        self.vote(self.center()[0], status=403)
        self.reviewer()
        self.vote(self.center()[0])
        self.send("account", action="logout")
        self.send("login", name="author", password=self.password)
        review = self.center()[0]
        self.assertEqual(review["stage"], "review")
        self.vote(review, evidence="Own report", status=403)
