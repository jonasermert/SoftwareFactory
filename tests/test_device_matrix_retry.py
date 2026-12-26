import json
from scripts.extensions.common import digest,now
from scripts.ops_core import Records
from test_phase52 import Fixture


class MatrixRetry(Fixture):
    def test_disconnect(self):
        path="integration_test/smoke_test.dart"
        (self.repo/"integration_test").mkdir()
        (self.repo/path).write_text("void main() {}")
        self.git("add",path)
        self.commit()
        from scripts.desktop_checkouts import git
        head=git(self.repo,"rev-parse","HEAD")
        rows=[]
        with self.store.access.transaction() as db:
            records=Records(db,"softwarefactory")
            records.save("machine","node",dict(id="node",state="active",verified=True,os="Linux",seen=now()))
            for size in ["compact","wide"]:
                row=dict(screen=size,kind="Android-Emulator",system="15")
                rows.append(row)
                records.save("device",size,dict(row,id=size,node="node",owner="admin",observed=now(),
                                               online=True,authorized=True,tests=["integration"]))
        self.ops("confirm",head,{"Test":path,"Objectives JSON":json.dumps(rows)},"p77")

        def ref(i):
            return digest([head,path,rows[i]])

        def request(i,status=200):
            self.ops("request",ref(i),{"Device":rows[i]["screen"]},"p77",status)
            with self.store.access.transaction() as db:
                return Records(db,"softwarefactory").get("deviceJob",ref(i))

        def result(i,job,status=200):
            return self.ops("result",ref(i),{"Result JSON":json.dumps(dict(job,state="passed"))},"p77",status)
        first=request(0)
        second=request(1)
        result(0,first)
        with self.store.access.transaction() as db:
            records=Records(db,"softwarefactory")
            device=records.get("device","wide")
            records.save("device","wide",dict(device,online=False))
        result(1,second,400)
        self.ops("cancel",ref(1),{},"p77")
        request(0,400)
        request(1,400)
        with self.store.access.transaction() as db:
            Records(db,"softwarefactory").save("device","wide",dict(device,observed=now()))
        fresh=request(1)
        self.assertNotEqual(second["id"],fresh["id"])
        result(1,second,400)
        self.assertIn("2 of 2 passed",str(result(1,fresh)))
