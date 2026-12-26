from pathlib import Path
import tempfile
import threading
import unittest
from unittest.mock import patch
from scripts.extensions import p084 as sdk
from scripts.desktop_checkouts import git


class Matrix(unittest.TestCase):
    def test_isolated(self):
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder).resolve()
            project=root/"app"
            project.mkdir()
            (project/"pubspec.yaml").write_text("name: app")
            git(project,"init","-q")
            git(project,"add",".")
            git(project,"-c","user.name=t","-c","user.email=t@example.invalid","commit","-qm","fixture")
            head=git(project,"rev-parse","HEAD")
            tools=[root/"one/flutter",root/"two/flutter"]
            for tool in tools:
                tool.parent.mkdir()
                tool.touch()
            barrier=threading.Barrier(2,timeout=10)
            caches=set()
            copies=set()
            real=sdk.subprocess.run
            def command(args,**kw):
                if str(args[0]) not in [str(t) for t in tools]:
                    return real(args,**kw)
                if args[1]=="pub":
                    caches.add(kw["env"]["PUB_CACHE"])
                    copies.add(kw["cwd"])
                    barrier.wait()
                    version="1" if args[0]==str(tools[0]) else "2"
                    (kw["cwd"]/"pubspec.lock").write_text("packages: {a: {version: "+version+"}}")
                return sdk.subprocess.CompletedProcess(args,0)
            with patch.dict(sdk.os.environ,{"PUB_CACHE":str(root/"empty")}),patch.object(sdk.subprocess,"run",command):
                first,second=sdk.matrix(tools,project,head,True,".",True)
            self.assertEqual(len(copies),2)
            self.assertEqual(len(caches),2)
            self.assertTrue(all(not p.exists() for p in copies))
            self.assertEqual(first["build"],"passed")
            self.assertEqual(sdk.delta(first["packages"],second["packages"]),{"a":["1","2"]})
            self.assertEqual(git(project,"status","--porcelain"),"")
            with self.assertRaises(ValueError):
                sdk.matrix([tools[0]]*2,project,head,True,".",True)
