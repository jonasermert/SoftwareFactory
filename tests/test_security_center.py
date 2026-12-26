from io import BytesIO
import json
from pathlib import Path
import subprocess
import tempfile
import time
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from scripts.access import Denied
from scripts.dashboard import Store
from scripts.desktop import session
from scripts.github_api import Problem
from scripts.security_center import SecurityCenter, TTL, decode, guard, inspect_packages, match


def package(version, direct=True):
    return dict(source="hosted", description=dict(name="demo", url="https://pub.dev"),
                version=version, dependency="direct main" if direct else "transitive")


def archive(fix="1.2.0"):
    data = BytesIO()
    span = dict(type="ECOSYSTEM", events=[{"introduced":"1.0.0"}, {"fixed":fix}])
    advisory = dict(id="GHSA-demo-advisory", aliases=["CVE-2000-0000","other"],
                    summary="Synthetic test record", database_specific={"severity":"HIGH"},
                    affected=[dict(package=dict(name="demo",ecosystem="Pub"), ranges=[span])])
    with ZipFile(data, "w") as out:
        out.writestr("a.json", json.dumps(advisory))
        out.writestr("b.json", json.dumps(dict(advisory,id="withdrawn",withdrawn="2026-01-01")))
    return data.getvalue()


def lock(version):
    return json.dumps(dict(packages={"demo":package(version)})).encode()


class Matching(unittest.TestCase):
    def test_exact_and_ranges(self):
        index = decode(archive())
        self.assertEqual(len(index["demo"]),1)
        for version, count in (("0.9.9",0),("1.0.0",1),("1.2.0-beta.1",1),("1.2.0",0),("1.2.1",0)):
            result = inspect_packages({"demo":package(version)},index)
            self.assertEqual(len(result["findings"]),count)
        self.assertTrue(match("2.0.0", {"versions":["2.0.0"]})[0])
        event = {"ranges":[{"type":"ECOSYSTEM","events":[{"introduced":"0"},{"last_affected":"2.0.0"}]}]}
        self.assertTrue(match("2.0.0",event)[0])
        self.assertFalse(match("2.0.0+1",event)[0])

    def test_transitive_and_other_sources(self):
        index = decode(archive())
        result = inspect_packages({"demo":package("1.1.0", False),"flutter":{"source":"sdk"}},index)
        self.assertEqual((result["checked"],result["skipped"]),(1,1))
        item, = result["findings"]
        self.assertFalse(item["direct"])
        self.assertEqual(item["cves"],["CVE-2000-0000"])
        self.assertEqual(item["fixed"],["1.2.0"])
        private = package("1.1.0")
        private["description"]["url"] = "https://private.invalid"
        self.assertFalse(inspect_packages({"demo":private},index)["findings"])

    def test_security_gate(self):
        index = decode(archive())
        guard(lock("1.0.0"),lock("1.2.0"),"demo",index)
        with self.assertRaisesRegex(Problem,"securityBlocked"):
            guard(lock("1.0.0"),lock("1.1.0"),"demo",index)
        index["other"] = index["demo"]
        other = package("1.1.0", False)
        other["description"]["name"] = "other"
        after = json.dumps({"packages":{"other":other,"demo":package("1.2.0")}})
        with self.assertRaisesRegex(Problem,"securityBlocked"):
            guard(lock("1.1.0"),after,"demo",index)


class LocalSecurity(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name).resolve()
        self.store = Store(base/"profile",base/"reports")
        self.app = session(self.store)
        self.addCleanup(self.app.close)
        self.host = self.store.overview
        self.center = self.host.security
        self.root = base/"checkout"
        self.root.mkdir()
        self.host.links.save({"demobooks":str(self.root)})
        (self.root/"pubspec.yaml").write_text("name: demobooks\ndependencies:\n  flutter: {sdk: flutter}\n  demo: ^1.0.0\n")
        self.file = self.root/"pubspec.lock"
        self.file.write_bytes(lock("1.0.0"))
        for args in (["init","-b","main"],["remote","add","origin","https://github.com/sample_apps/demobooks.git"],
                     ["add","."],["-c","user.name=Test","-c","user.email=test@example.com","commit","-m","fixture"]):
            subprocess.run(["git",*args],cwd=self.root,check=True,stdout=subprocess.PIPE)

    def test_cache_scope_and_alerts(self):
        with patch("scripts.security_center.download",return_value=archive()) as fetch:
            self.center.scan()
            self.center.scan()
            fetch.assert_called_once_with()
        self.assertEqual(self.center.warnings[0]["severity"],"HIGH")
        with self.assertRaises(Denied):
            self.host.handle({"action":"securityStatus"},{"role":"viewer"})
        self.assertEqual(self.app.dispatch("overview",'{"action":"securityStatus"}')["status"],401)
        self.app.dispatch("setup",json.dumps({"name":"admin","password":"local-test-password"}))
        response = self.app.dispatch("overview",'{"action":"securityStatus"}')["body"]
        self.assertTrue(response["rows"][0]["findings"][0]["upgradable"])
        self.assertIn("GHSA-demo-advisory",json.dumps(self.app.dispatch("snapshot","")["body"]["securityAlerts"]))
        restored = SecurityCenter(self.host)
        with patch("scripts.security_center.download",side_effect=OSError):
            restored.scan(True)
            self.assertEqual(restored.result["status"],"cached")
            restored.fetched = time.time()-TTL-1
            with self.assertRaisesRegex(Problem,"securityStale"):
                restored.fresh_index()
            self.file.unlink()
            restored.scan()
            self.assertEqual(restored.result["rows"][0]["error"],"lock")

    def test_offline_never_reports_clean(self):
        with patch("scripts.security_center.download",side_effect=OSError):
            self.center.scan()
        self.assertEqual(self.center.result["status"],"unavailable")
        self.assertEqual(self.center.result["rows"][0]["error"],"feed")

    def test_update_rechecked_before_apply(self):
        user = {"role":"admin","sid":5}
        with patch("scripts.security_center.download",return_value=archive()):
            self.center.scan()
        def run(mode,path,cancel):
            if mode.startswith("upgrade:"):
                (path/"pubspec.lock").write_bytes(lock("1.2.0"))
            return True
        with patch("scripts.dependencies.run_command",side_effect=run):
            job = self.host.handle(dict(action="preparePackage", key="demobooks", package="demo",
                                      directory=str(self.root),security=True),user)
            self.host.dependencies.thread.join(10)
            self.assertEqual(self.host.dependencies.job["state"],"ready")
            self.center.index = decode(archive("1.3.0"))
            with self.assertRaisesRegex(Problem,"securityBlocked"):
                self.host.handle(dict(action="applyPackage",id=job["id"]),user)
            self.assertEqual(self.file.read_bytes(),lock("1.0.0"))
        # Restoring the original feed permits the same reviewed candidate.
        self.center.index = decode(archive())
        with patch("scripts.dependencies.run_command",return_value=True):
            self.host.handle(dict(action="applyPackage",id=job["id"]),user)
            self.host.dependencies.thread.join(10)
            self.center.thread.join(10)
        self.assertEqual(self.file.read_bytes(),lock("1.2.0"))
        self.assertEqual(self.center.warnings,[])
        self.assertEqual(self.center.result["rows"][0]["checked"],1)
