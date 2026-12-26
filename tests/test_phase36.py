import json
import os
from datetime import datetime, timezone, timedelta
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import subprocess
from urllib.request import urlopen
from threading import Thread

from scripts.dashboard import Store, handler, ThreadingHTTPServer
from scripts.desktop import session
from scripts.github_api import Problem
from scripts.access import Denied
from scripts.desktop_checks import command_args


class Phase36(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name).resolve()
        self.store = Store(base/"profile", base/"reports")
        self.app = session(self.store)
        self.addCleanup(self.app.close)
        self.host = self.store.overview
        self.manager = self.host.dependencies
        self.user = {"role":"admin","sid":5}
        self.root = base/"checkout"
        self.root.mkdir()
        self.host.links.save({"demobooks":str(self.root)})
        self.spec = self.root/"pubspec.yaml"
        self.lock = self.root/"pubspec.lock"
        self.spec.write_text("name: demobooks\nenvironment:\n  sdk: ^3.10.0\ndependencies:\n  flutter: {sdk: flutter}\n  vm_service: ^15.0.0\n")
        self.lock.write_text("packages:\n  vm_service:\n    version: '15.3.0'\n")
        self.git("init","-b","main")
        self.git("remote","add","origin","https://github.com/sample_apps/demobooks.git")
        self.commit()

    def git(self,*args):
        subprocess.run(["git","-C",str(self.root),*args],check=True,stdout=subprocess.PIPE)

    def commit(self):
        self.git("add",".")
        self.git("-c","user.name=Test","-c","user.email=test@example.com","commit","-m","fixture")

    def call(self,action,**kw):
        return self.host.handle(dict(action=action,**kw),self.user)

    def prepare(self):
        self.call("preparePackage", key="demobooks", package="vm_service",
                  directory=str(self.root),offline=True)
        self.manager.thread.join(180)
        return self.call("packageStatus",id=self.manager.job["id"])

    def fake(self, mode, path, cancel):
        if mode == "syncLock":
            return path == self.root
        self.assertNotEqual(path,self.root)
        if mode.startswith("upgrade:"):
            (path/"pubspec.lock").write_text(self.lock.read_text().replace("15.3","15.4"))
        return True

    def test_preview_apply_and_conflict(self):
        self.assertEqual(self.call("packages")["projects"][0]["packages"][0]["current"],"15.3.0")
        with patch("scripts.dependencies.run_command",side_effect=self.fake) as run:
            job=self.prepare()
            self.assertEqual(job["state"],"ready")
            self.assertEqual([x.args[0] for x in run.call_args_list],["upgrade:offline:vm_service","analyze","test"])
            self.assertIn("15.3",self.lock.read_text())
            self.lock.write_text(self.lock.read_text()+"# user edit\n")
            with self.assertRaisesRegex(Problem,"changed"):
                self.call("applyPackage",id=job["id"])
            self.assertIn("user edit",self.lock.read_text())
            self.git("restore","pubspec.lock")
            self.call("applyPackage",id=job["id"])
            self.assertIn("15.4",self.lock.read_text())
            with self.assertRaises(Problem):
                self.call("applyPackage",id=job["id"])

    def test_failed_tests_do_not_change_lock(self):
        with patch("scripts.dependencies.run_command",side_effect=lambda m,p,c:m!="test" and self.fake(m,p,c)):
            job=self.prepare()
        self.assertEqual(job["state"],"testFailed")
        with self.assertRaises(Problem):
            self.call("applyPackage",id=job["id"])
        self.assertIn("15.3",self.lock.read_text())

    def test_permissions(self):
        for action in ("packages","preparePackage","applyPackage","packageStatus","cancelPackage"):
            with self.assertRaises(Denied):
                self.host.handle({"action":action},{"role":"viewer"})
        for value in ("upgrade:foo bar","upgrade:--major-versions","upgrade:foo&echo"):
            with self.assertRaises(Problem):
                command_args(value)
        self.assertEqual(self.app.dispatch("overview",'{"action":"packages"}')["status"],401)

    @unittest.skipUnless(os.getenv("FACTORY_PUB_FIXTURE")=="1","needs cached vm_service versions 15.3 and 15.4")
    def test_real_offline_upgrade(self):
        self.spec.write_text(self.spec.read_text().replace("^15.0.0","15.3.0"))
        self.lock.unlink()
        (self.root/".gitignore").write_text(".dart_tool/\nbuild/\n")
        subprocess.run(["flutter","pub","get","--offline"],cwd=self.root,check=True)
        self.spec.write_text(self.spec.read_text().replace("15.3.0","^15.0.0")+"dev_dependencies:\n  flutter_test: {sdk: flutter}\n")
        (self.root/"test").mkdir()
        (self.root/"test/app_test.dart").write_text("import 'package:flutter_test/flutter_test.dart';\nvoid main(){test('sum',()=>expect(1+1,2));}\n")
        self.commit()
        job=self.prepare()
        self.assertEqual(job["state"],"ready",job)
        self.assertIn("15.3.0",self.lock.read_text())
        self.call("applyPackage",id=job["id"])
        self.manager.thread.join(120)
        self.assertEqual(self.manager.job["state"],"applied")
        self.assertIn("15.4.0",self.lock.read_text())

    def test_status_samples_recovery_and_gaps(self):
        status=self.store.service_status
        now=datetime(2026,1,1,tzinfo=timezone.utc)
        with patch("scripts.service_status.datetime") as clock:
            for i,ok in enumerate([True,False,False,True]):
                clock.now.return_value=now+timedelta(minutes=i)
                with patch.object(status,"checks",return_value={"api":lambda:ok,"sdk":lambda:None}):
                    status.read()
                    data=self.app.dispatch("status","")["body"]
        self.assertEqual(data["history"],{"api":{"2026-01-01":[2,4]}})
        self.assertEqual(len(data["incidents"]),1)
        self.assertEqual(data["incidents"][0]["end"],int(now.timestamp())+180)

    def test_public_status_omits_project_data(self):
        store=Store(self.root/"state",self.root/"reports")
        with ThreadingHTTPServer(("127.0.0.1",0),None) as server:
            server.RequestHandlerClass=handler(store,self.root,server.server_port)
            Thread(target=server.serve_forever,daemon=True).start()
            try:
                with urlopen(f"http://127.0.0.1:{server.server_port}/api/status") as response:
                    data=json.load(response)
                self.assertTrue(data["components"]["board"])
                self.assertTrue(data["components"]["api"])
                for word in ("demobooks",str(self.root),"admin","token","directory"):
                    self.assertNotIn(word,json.dumps(data))
            finally:
                server.shutdown()

    def test_versions_do_not_downgrade(self):
        from scripts.dependencies import newer
        self.assertTrue(newer("1.10.0", "1.9.9"))
        self.assertTrue(newer("1.0.0", "1.0.0-beta.3"))
        self.assertFalse(newer("1.0.0-beta.1", "1.0.0"))
        self.assertFalse(newer("2.0.0", "2.0.0"))
        self.assertFalse(newer("1.1.1", "1.1.1+2"))

    def test_dashboard_transport_with_web_dependency_preview(self):
        import os
        from urllib.request import Request
        root=self.root.parent
        config=root/"allowed.json"
        config.write_text(json.dumps({"demobooks":str(self.root)}))
        with patch.dict(os.environ,FACTORY_WEB_CHECKOUTS=str(config),FACTORY_WEB_TOOLS="1"):
            store=Store(root/"state",root/"reports")
            store.access.bootstrap("testadmin","local-test-password")
            with ThreadingHTTPServer(("127.0.0.1",0),None) as server:
                server.RequestHandlerClass=handler(store,self.root,server.server_port)
                Thread(target=server.serve_forever,daemon=True).start()
                base=f"http://127.0.0.1:{server.server_port}"
                headers={"Content-Type":"application/json","Origin":base}
                def post(path,**args):
                    req=Request(base+"/api/"+path,data=json.dumps(args).encode(),headers=headers)
                    with urlopen(req,timeout=5) as response:
                        if path=="login":
                            headers["Cookie"]=response.headers["Set-Cookie"].split(";")[0]
                        return json.load(response)
                try:
                    post("login",name="testadmin",password="local-test-password")
                    catalog=post("overview",action="packages")
                    self.assertEqual(catalog["projects"][0]["packages"][0]["name"],"vm_service")
                    with patch("scripts.dependencies.run_command",side_effect=self.fake):
                        job=post("overview",action="preparePackage",key="demobooks",
                                 package="vm_service",directory=str(self.root))
                        store.overview.dependencies.thread.join(10)
                        result=post("overview",action="packageStatus",id=job["id"])
                        self.assertEqual(result["state"],"ready")
                        post("overview",action="cancelPackage",id=job["id"])
                        self.assertIn("15.3",self.lock.read_text())
                finally:
                    server.shutdown()
