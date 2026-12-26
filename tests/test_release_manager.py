import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch, Mock
from zipfile import ZipFile

from scripts import release_github
from scripts.access import Denied
from scripts.dashboard import Store
from scripts.desktop import session
from scripts.github_api import Problem
from scripts.release_manager import CHECKLIST, plan, digest


class Releases(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name).resolve()
        self.store = Store(base/"profile",base/"reports")
        self.app = session(self.store)
        self.addCleanup(self.app.close)
        self.host = self.store.overview
        self.manager = self.host.releases
        self.root = base/"checkout"
        self.root.mkdir()
        self.host.links.save({"demobooks":str(self.root)})
        self.spec = self.root/"pubspec.yaml"
        self.spec.write_text("""name: demobooks
version: 1.0.0+4
environment:
  sdk: ^3.10.0
dependencies:
  flutter: {sdk: flutter}
dev_dependencies:
  flutter_test: {sdk: flutter}
""")
        (self.root/"pubspec.lock").write_text("packages: {}\n")
        for directory in ("lib", "web", "test"):
            (self.root/directory).mkdir()
        (self.root/"lib/main.dart").write_text("import 'package:flutter/widgets.dart';\nint sum(int a,int b)=>a+b;\nvoid main()=>runApp(Text(sum(1,2).toString(),textDirection:TextDirection.ltr));\n")
        (self.root/"web/index.html").write_text('<html><body><script src="flutter_bootstrap.js"></script></body></html>')
        (self.root/"test/app_test.dart").write_text("import 'package:flutter_test/flutter_test.dart';\nimport 'package:demobooks/main.dart';\nvoid main(){test('sum',()=>expect(sum(1,2),3));}\n")
        (self.root/".gitignore").write_text(".dart_tool/\nbuild/\n")
        self.git("init","-b","main")
        self.git("remote","add","origin","https://github.com/sample_apps/demobooks.git")
        self.commit("ft: Library")
        self.app.dispatch("setup",json.dumps({"name":"admin","password":"local-test-password"}))
        self.user=self.app.dispatch("snapshot","")["body"]["user"]

    def git(self,*args):
        subprocess.run(["git","-C",str(self.root),*args],check=True,stdout=subprocess.PIPE)

    def commit(self,msg):
        self.git("add",".")
        self.git("-c","user.name=Test","-c","user.email=test@example.com","commit","-m",msg)

    def call(self,action,**args):
        return self.host.handle(dict(action=action,key="demobooks",**args),self.user)

    def build(self):
        p=self.call("releasePlan")["plan"]
        self.call("releaseBuild",fingerprint=p["fingerprint"],target="web",offline=True)
        self.manager.thread.join(240)
        return self.manager.job

    def fake(self,mode,folder,cancel):
        if mode=="coverage":
            (folder/"coverage").mkdir()
            (folder/"coverage/lcov.info").write_text("SF:lib/main.dart\nDA:1,1\nend_of_record\n")
        if mode=="releaseWeb":
            (folder/"build/web").mkdir(parents=True)
            (folder/"build/web/index.html").write_text("demo")
        return True

    def approve(self,job):
        return dict(id=job["id"],checks=CHECKLIST,sha256=job["sha256"],
                    confirm=job["repository"]+"@"+job["tag"],notes=job["notes"])

    def test_version_plan_and_explicit_change(self):
        self.git("tag","v1.0.0")
        (self.root/"CHANGELOG.md").write_text("Demo")
        self.commit("feat(search): Filter")
        p=self.call("releasePlan")["plan"]
        self.assertEqual(p["suggested"],"1.1.0+5")
        self.assertIn("Filter",p["notes"])
        self.assertNotIn("Library",p["notes"])
        with self.assertRaisesRegex(Problem,"version"):
            self.call("releaseBuild",fingerprint=p["fingerprint"],target="web")
        self.call("releaseVersion",fingerprint=p["fingerprint"])
        self.assertIn("1.1.0+5",self.spec.read_text())
        self.assertEqual(self.call("releasePlan")["issue"],"dirty")
        self.commit("chore: Version")
        self.assertEqual(self.call("releasePlan")["plan"]["version"],"1.1.0+5")

    def test_approval_session_hash_and_dirty_tree(self):
        with patch("scripts.release_manager.run_command",side_effect=self.fake):
            job=self.build()
        self.assertEqual(job["state"],"ready",job)
        self.assertEqual(self.manager.history("demobooks")[0]["sha256"],job["sha256"])
        data=self.approve(job)
        with self.assertRaisesRegex(Problem,"approval"):
            self.call("releasePublish",**dict(data,checks=[]))
        with self.assertRaisesRegex(Problem,"approval"):
            self.call("releasePublish",**dict(data,confirm="yes"))
        with self.assertRaisesRegex(Problem,"invalid"):
            self.host.handle(dict(data,action="releasePublish",key="demobooks"),dict(self.user,sid=77))
        self.spec.write_text(self.spec.read_text()+"# user edit\n")
        self.assertEqual(self.call("releasePlan")["issue"],"dirty")
        self.git("restore","pubspec.yaml")
        self.manager.artifact(job["id"],self.user).write_bytes(b"other")
        with self.assertRaisesRegex(Problem,"artifact"):
            self.call("releasePublish",**data)

    def test_approval_publishes_once(self):
        with patch("scripts.release_manager.run_command",side_effect=self.fake):
            job=self.build()
        with patch("scripts.release_github.client_for"), patch("scripts.release_github.publish",return_value="https://github.com/example") as send:
            self.call("releasePublish",**self.approve(job))
            self.manager.thread.join(10)
            self.assertEqual(self.manager.job["state"],"published",self.manager.job)
            with self.assertRaises(Problem):
                self.call("releasePublish",**self.approve(job))
            send.assert_called_once()

    def test_failure_and_roles(self):
        for action in ("releaseList","releasePlan","releaseBuild","releaseVersion","releasePublish","releaseStatus"):
            with self.assertRaises(Denied):
                self.host.handle({"action":action},{"role":"viewer"})
        with patch("scripts.release_manager.run_command",return_value=False):
            job=self.build()
        self.assertEqual(job["state"],"failed")
        self.assertNotIn("file",job)

    @unittest.skipUnless(os.environ.get("FACTORY_RELEASE_TEST")=="1","needs cached Flutter SDK")
    def test_real_web_build(self):
        (self.root/"pubspec.lock").unlink()
        subprocess.run(["flutter","--suppress-analytics","pub","get","--offline"],cwd=self.root,check=True)
        self.commit("chore: lock")
        job=self.build()
        self.assertEqual(job["state"],"ready",job)
        artifact=self.manager.artifact(job["id"],self.user)
        self.assertEqual(digest(artifact),job["sha256"])
        with ZipFile(artifact) as bundle:
            self.assertIn("main.dart.js",bundle.namelist())
        self.assertFalse((self.root/"build").exists())

    def test_existing_tag_and_wrong_remote_digest_block_publication(self):
        with patch("scripts.release_manager.run_command",side_effect=self.fake):
            job=self.build()
        client=Mock(token=None)
        client.api.return_value = None
        client.verify.return_value = job["repository"].split("/")[0].lower()
        artifact=Path(job["path"])
        prefix="repos/"+job["repository"]
        ref="refs/tags/"+job["tag"]
        saved={}
        def api(path, data=None):
            if path==prefix:
                return dict(full_name=job["repository"],permissions={"push":True},id=job["repositoryId"])
            if "/commits/" in path:
                return {"sha":job["head"]}
            if "/matching-refs/" in path:
                return [{"ref":ref}] if existing else []
            if path==prefix+"/releases":
                self.assertTrue(data["draft"])
                saved.update(data,id=42)
                return saved
            if path==prefix+"/releases/42":
                return dict(saved,assets=[dict(name=artifact.name,state="uploaded",size=job["size"],
                                                digest="sha256:"+checksum)])
            if path==prefix+"/git/refs":
                self.assertEqual(data,{"ref":ref,"sha":job["head"]})
                return {"ref":ref,"object":{"sha":job["head"]}}
            if "/git/ref/tags/" in path:
                return {"object":{"sha":job["head"]}}
            self.fail(path)
        client.api.side_effect=api
        def send():
            return release_github.publish(client,job,artifact,"Review",Mock(),Mock())
        with patch("scripts.release_github.cli", return_value=json.dumps(
                dict(id=42,draft=False,tag_name=job["tag"])).encode()) as cli:
            existing=True
            owner=client.verify.return_value
            client.verify.return_value="someone"
            with self.assertRaisesRegex(Problem,"owner"):
                send()
            client.verify.return_value=owner
            with self.assertRaisesRegex(Problem,"tagExists"):
                send()
            cli.assert_not_called()
            existing=False
            checksum="0"*64
            with self.assertRaisesRegex(Problem,"draftMismatch"):
                send()
            self.assertEqual(cli.call_count,1)
            checksum=job["sha256"]
            self.assertTrue(send().endswith("/tag/"+job["tag"]))
            self.assertIn("PATCH",cli.call_args.args)

    def test_download_rejects_unscoped_records(self):
        with patch("scripts.release_manager.run_command",side_effect=self.fake):
            job=self.build()
        with self.assertRaises(Denied):
            self.manager.artifact(job["id"],{"role":"viewer"})
        with self.assertRaises(Denied):
            self.manager.artifact("../record.json",self.user)
        self.host.links.save({})
        with self.assertRaises(Denied):
            self.manager.artifact(job["id"],self.user)

    def test_web_release_download_and_restricted_session(self):
        from scripts.dashboard import handler, ThreadingHTTPServer
        from threading import Thread
        from urllib.request import Request, urlopen
        from urllib.error import HTTPError
        with patch("scripts.release_manager.run_command",side_effect=self.fake):
            job=self.build()
        with ThreadingHTTPServer(("127.0.0.1",0),None) as server:
            server.RequestHandlerClass=handler(self.store,self.root,server.server_port)
            Thread(target=server.serve_forever,daemon=True).start()
            base=f"http://127.0.0.1:{server.server_port}"
            url=base+"/api/release-build/"+job["id"]
            try:
                with self.assertRaises(HTTPError) as err:
                    urlopen(url)
                self.assertEqual(err.exception.code,403)
                headers={"Content-Type":"application/json","Origin":base}
                login=json.dumps(dict(name="admin",password="local-test-password")).encode()
                with urlopen(Request(base+"/api/login",data=login,headers=headers)) as res:
                    headers["Cookie"]=res.headers["Set-Cookie"].split(";")[0]
                with urlopen(Request(url,headers=headers)) as res:
                    self.assertIn(job["file"],res.headers["Content-Disposition"])
                    self.assertEqual(res.read(),Path(job["path"]).read_bytes())
                with urlopen(Request(base+"/api/overview",data=b'{"action":"releaseList"}',headers=headers)) as res:
                    self.assertEqual(json.load(res)["projects"][0]["key"],"demobooks")
            finally:
                server.shutdown()
