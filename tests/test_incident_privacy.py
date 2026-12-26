import tempfile,unittest
from pathlib import Path
from types import SimpleNamespace
from scripts.dashboard import Store
from scripts.ops_core import Context
from scripts.extensions.p092 import panel,digest


class IncidentPrivacy(unittest.TestCase):
    def test_explicit_publication(self):
        with tempfile.TemporaryDirectory() as tmp:
            store=Store(Path(tmp),Path(tmp)/"runs")
            store.overview=SimpleNamespace(desktop=False,tools=False)
            store.access.bootstrap("operator","Test-Probe-992!pass")
            def act(op,**fields):
                with store.access.transaction() as db:
                    c=Context(store,db,dict(name="operator",role="admin"),"softwarefactory",dict(op=op,fields=fields))
                    if op!="new":
                        item=c.all("incident")[0]
                        c.ref=item["id"]
                        fields["token"]=digest(item)
                    list(panel(c))
            act("new",Component="api,board",Severity="high",Account="operator")
            act("update",Revision="Cause recognised",Internal="private note",Draft="Test message")
            self.assertEqual(store.service_status.read()["bulletins"],[])
            act("publish",Confirmation="PUBLICATIONS")
            rows=store.service_status.read()["bulletins"]
            self.assertEqual({r["component"] for r in rows},{"api","board"})
            self.assertNotIn("private note",str(rows))
            self.assertNotIn("operator",str(rows))
            act("update",Revision="Observation",Internal="Second note",Draft="Draft")
            act("update",Revision="Fixed",Internal="resolved",Draft="End date")
            self.assertEqual(store.service_status.read()["bulletins"],rows)
            with store.access.transaction() as db:
                self.assertEqual(db.execute("SELECT COUNT(*) FROM tasks").fetchone()[0],1)
