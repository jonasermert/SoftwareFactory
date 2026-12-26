from test_phase52 import Fixture
from scripts.ops_core import Records
from scripts.extensions.p090 import key
from scripts.extensions.common import digest,now


class Inbox(Fixture):
    def assign(self,document):
        ref=document["sha256"]
        row=dict(ref=ref,people=["admin","reviewer","reviewer"],due=now()+3600)
        with self.store.access.transaction() as db:
            records=Records(db,"softwarefactory")
            records.save("assignment",ref,row)
            records.save("assignment",ref,row)
        return key("admin",ref,digest(row))

    def test_isolation(self):
        ref=self.assign(self.export())
        self.assertIn("1 unread",self.ops(page="p90")["cards"][0]["title"])
        self.assertIn("0 unread",self.ops("done",ref,page="p90")["cards"][0]["title"])
        self.reviewer()
        self.assertIn("1 unread",self.ops(page="p90")["cards"][0]["title"])
        self.ops("done",ref,page="p90",status=400)
        self.send("account",action="logout")
        self.send("login",name="admin",password=self.password)
        self.assertIn("0 unread",self.ops(page="p90")["cards"][0]["title"])
        self.fields["tests"]="Additional case"
        self.assign(self.export())
        self.assertIn("1 unread",self.ops(page="p90")["cards"][0]["title"])
        self.send("account",action="logout")
        self.send("login",name="reviewer",password=self.password)
        self.assertIn("Review assignment",str(self.ops(page="p90")))
        with self.store.access.transaction() as db:
            db.execute("UPDATE accounts SET projects='[]' WHERE name='reviewer'")
        result=self.ops(page="p90",status=403)
        self.assertNotIn("Review assignment",str(result))
        self.assertNotIn("github.com",str(result))
