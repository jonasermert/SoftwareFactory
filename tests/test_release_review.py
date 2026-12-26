from datetime import datetime, timezone
import json
import unittest
from scripts.release_review import audit, compare_cost


class ReleaseReview(unittest.TestCase):
    def setUp(self):
        self.commit = "a"*40
        self.clock = datetime(2026,12,20,tzinfo=timezone.utc)
        self.web = dict(commit=self.commit, mode="real", passed=True, reference="run",
            limits="test dataset", rollback="previous", rollbackTested=True, risks=[],
            checkedAt="2026-12-19T00:00:00Z", validUntil="2026-12-21T00:00:00Z")
        cost = dict(sample="same-task",workMinutes=10,waitMinutes=2,reworkMinutes=1)
        self.data = dict(schema="factory.candidate.v1",commit=self.commit,required=["web"],
            owner="operator",reviewer="independent",decision="release",rationale="private note",
            installationGuide="install",operationsGuide="ops",reviewReference="check-9",
            phase500=cost,current=dict(cost,reworkMinutes=5),platforms={"web":self.web})

    def run_review(self):
        return audit(self.data,self.commit,self.clock)

    def test_complete_is_not_a_release(self):
        report = self.run_review()
        self.assertTrue(report["evidenceComplete"])
        self.assertIsNone(report["release"])
        self.assertNotIn("private note",json.dumps(report))
        self.assertEqual(report["differenceFrom500"]["totalMinutes"],4)
        self.data["decision"]="stop"
        self.assertEqual(self.run_review()["decision"],"stop")

    def test_independent_review_and_unknown_cost(self):
        self.data.update(reviewer=" OPERATOR ", current={})
        self.assertEqual(self.run_review()["globalBlockers"],["independent-review","cost-comparison"])
        self.assertIsNone(compare_cost(self.data["phase500"],dict(self.data["phase500"],workMinutes=True)))
        self.assertIsNone(compare_cost(self.data["phase500"],dict(self.data["phase500"],sample="other")))

    def test_platform_specific_blockers(self):
        self.data["required"].append("windows")
        self.web.update(mode="simulation", commit="b"*40, rollbackTested=False,
                        risks=[dict(reference="ticket",state="open")],
                        validUntil=self.clock.isoformat())
        report = self.run_review()
        self.assertTrue(report["inconsistent"])
        self.assertEqual(report["platforms"][0]["blockers"],
            ["commit","test","rollback","expired-or-future","risk-1-owner-or-reference","risk-1-unresolved"])
        self.assertEqual(report["platforms"][1]["blockers"],["platform-missing"])

    def test_invalid_candidate_and_duplicates(self):
        with self.assertRaises(ValueError):
            audit(self.data,"b"*40,self.clock)
        self.data["required"].append("web")
        with self.assertRaises(ValueError):
            self.run_review()
