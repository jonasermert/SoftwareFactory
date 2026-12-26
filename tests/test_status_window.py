from datetime import datetime,timezone
import json
from scripts.extensions import p091
from scripts.ops_core import Records
from scripts.extensions.common import digest
from test_phase52 import Fixture


class Window(Fixture):
    def test_budget_and_midnight(self):
        days=["2026-02-01","2026-02-02","2026-02-03"]
        first=int(datetime.fromisoformat(days[0]).replace(tzinfo=timezone.utc).timestamp())
        history={days[0]:[1399,1400],days[1]:[0,1440],days[2]:[100,100]}
        result=p091.evaluate(days,history,99,10,[days[1]])
        self.assertEqual((result["remaining"],result["unknown"],result["failed"]),(14,1380,1))
        events=p091.windows(dict(incidents=[dict(component="api",start=first+30,end=None)]),
                            "api",days,[days[1]])
        runs=[dict(id=str(n),started=first+n*86400+60,ended=first+n*86400+120) for n in range(4)]
        self.assertEqual(p091.affected(events,"api",runs,first+400000),["0","2"])

    def test_private_notes(self):
        self.ops("new","",{"Component":"api,board","Severity":"high","Account":"admin"},"p92")
        def row():
            with self.store.access.transaction() as db:
                return Records(db,"softwarefactory").all("incident")[0]
        def update(stage):
            incident=row()
            self.ops("update",incident["id"],dict(token=digest(incident),Revision=stage,
                     Internal="PRIVATE_NOTE",Draft="public summary"),"p92")
        update("Cause recognised")
        self.assertFalse(self.store.service_status.read()["bulletins"])
        update("Observation")
        update("Fixed")
        incident=row()
        self.assertTrue(incident["task"])
        self.ops("publish",incident["id"],dict(token=digest(incident),
                 Confirmation="PUBLICATIONS"),"p92")
        public=self.store.service_status.read()
        self.assertEqual({r["component"] for r in public["bulletins"]},{"api","board"})
        self.assertNotIn("PRIVATE_NOTE",json.dumps(public))
        self.assertTrue(all(r["published"]=="public summary" for r in public["bulletins"]))
