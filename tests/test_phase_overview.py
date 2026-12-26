import json
from scripts.acceptance.overview import status
from scripts.extensions.common import digest
from test_phase52 import Fixture


class PhaseOverview(Fixture):
    def summary(self):
        return json.loads(self.ops(page="phase_overview")["cards"][0]["export"])

    def test_scoped_report_and_commit_change(self):
        data = self.summary()
        self.assertEqual(len(data["entries"]), 819)
        self.assertEqual(data["counts"], {"open":819})
        self.assertIsNone(data["release"])
        start = self.ops(page="proof_hosts")["cards"][1]["actions"][0]
        fields = dict(start["fixed"], Environment="private-host", Evidence="private-reference",
                      **{f"Check {i}":"private-observation" for i in range(1,4)})
        self.ops("record","44",fields,"proof_hosts")
        self.assertEqual(self.summary()["counts"]["Review pending"],1)
        self.reviewer()
        fixed = self.ops(page="proof_hosts")["cards"][1]["actions"][0]["fixed"]
        self.ops("verify","44",dict(fixed,Reason="ok"),"proof_hosts")
        verified = self.summary()
        self.assertEqual(verified["counts"]["verified"],1)
        self.assertNotIn("private-",json.dumps(verified))
        self.commit()
        self.assertEqual(self.summary()["counts"]["different commit"],1)
        self.ops("record","44",{},"phase_overview",status=400)

    def test_invalid_review(self):
        case = dict(issue=77)
        row = dict(issue=77, commit="abc", contract=digest(case), time=5, author="demo",
                   review=dict(actor=" DEMO ", time=6, accepted=True))
        self.assertEqual(status(row,case,"abc",10),"Review review")
        self.assertEqual(status(row,case,"abc",4),"Check time")
        self.assertEqual(status(row,dict(issue=77, revised=True),"abc",10),"Criteria modified")
