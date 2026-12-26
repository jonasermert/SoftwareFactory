from unittest.mock import Mock, patch
import json
from test_phase52 import Fixture
from scripts.extensions.lab.live import read, compare
from scripts.access import Denied


class Live(Fixture):
    def test_pr(self):
        repo = "jonasermert/softwarefactory"
        sha = "a"*40
        row = dict(number=42,base=dict(repo=dict(full_name=repo),sha="b"*40,ref="main"),
                   head={"sha":sha},merged=False,draft=False,state="open")
        checks = dict(total_count=1,check_runs=[dict(head_sha=sha,name="test",status="completed",conclusion="success")])
        client = Mock()
        client.api.side_effect=[row,checks,row]
        with patch.object(self.store.overview.catalog,"client",return_value=client):
            out = self.ops("read","",{"PR":"42","Head":sha,"Target":"main","Checks":"test"},"merge_view")
        report = json.loads(out["cards"][-1]["export"])
        self.assertEqual(report["issues"],[])
        self.assertEqual(compare(report,sha,"main",["missing"]),["missing"])
        client.api.side_effect=[row,checks,dict(row,draft=True)]
        self.assertRaises(Denied,read,client,repo,42)

    def test_visibility(self):
        self.reviewer(role="viewer")
        out = self.ops(page="project_stats")
        self.assertEqual(list(json.loads(out["cards"][0]["export"])),["softwarefactory"])
        self.ops("read","",{"PR":"42"},"merge_view",400)
