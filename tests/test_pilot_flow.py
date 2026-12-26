from datetime import datetime, timezone
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import time
from unittest import TestCase
from unittest.mock import patch

from scripts.access import Access, Denied
from scripts.campaign import plan
from scripts.pilot import panel, refresh, release_proof
from scripts.projects import registry
from scripts.policy import ROOT
from scripts.quality import plan as required


class PilotFlow(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.path = self.folder / "plan.yaml"
        self.path.write_bytes((ROOT / "campaigns/regression-pilot.yaml").read_bytes())
        self.items = plan(self.path)
        self.access = Access(self.folder / "board.sqlite3", registry())
        self.user = {"name": "ops", "role": "operator", "projects": [i["project"] for i in self.items]}
        self.pulls = {}
        for item in self.items:
            self.pulls[item["project"]] = dict(
                url=f"https://github.com/{item['repository']}/pull/{item['pr']}",
                number=item["pr"], state="OPEN", isDraft=True, isCrossRepository=False,
                baseRefName=item["base"], headRefName=item["branch"], headRefOid=item["spec"],
                commits=[{"oid": item["spec"]}], files=[{"path": "docs/specs/regression-pilot.md"}],
                body=f"Refs #{item['issue']}", author={"login": "dev"}, reviews=[])

    def sync(self):
        self.data = refresh(self.access, self.path, lambda i: self.pulls[i["project"]])
        return self.data["projects"]

    def decide(self, n=0, verdict="approve", revision=None):
        row = self.data["projects"][n]
        with self.access.transaction() as db:
            self.data = panel(db, self.user, dict(project=row["project"], action=row["action"],
                revision=revision or self.data["revision"], reason="Manually checked", verdict=verdict), registry())
        return self.data["projects"][n]["status"]

    def implement(self, n=0):
        item = self.items[n]
        pr = self.pulls[item["project"]]
        head = str(n+1)*40
        pr.update(isDraft=False, headRefOid=head,
                  reviews=[dict(author={"login": "independent"}, state="APPROVED", commit=dict(oid=head))])
        report = dict(head=head, project=item["project"], repository=item["repository"], status="passed",
                      coverage=dict(passed=True, covered=7, total=10, minimum=0),
                      steps=[dict(argv=cmd, cwd=cwd, exit_code=0, status="passed")
                             for cwd, cmd in required(item["project"])])
        path = self.folder / item["report"]
        path.write_text(json.dumps(report))
        return pr, path

    def advance(self, n):
        self.assertEqual(self.sync()[n]["action"], "spec")
        self.decide(n)
        pr, _ = self.implement(n)
        self.assertEqual(self.sync()[n]["action"], "accept")
        self.assertEqual(self.decide(n), "awaiting-merge")
        pr.update(state="MERGED", mergedAt=datetime.fromtimestamp(time.time()+n, timezone.utc).isoformat())

    def test_full_chain(self):
        self.assertEqual(self.sync()[1]["status"], "waiting")
        self.advance(0)
        self.advance(1)
        self.assertEqual([r["status"] for r in self.sync()], ["accepted", "accepted"])
        with patch("scripts.pilot.local", return_value=self.access):
            self.assertEqual(release_proof(), self.data["evidence"])
            with patch("scripts.pilot.time.time", return_value=time.time()+3700):
                self.assertIsNone(release_proof())

    def test_missing_approval_and_wrong_issue(self):
        pr, _ = self.implement()
        self.assertEqual(self.sync()[0]["status"], "spec-unapproved")
        pr.update(body="Refs #999")
        self.assertEqual(self.sync()[0]["status"], "issue-required")
        pr.update(baseRefName="wrong")
        self.assertEqual(self.sync()[0]["status"], "wrong-target")

    def test_role_revision_and_audit(self):
        self.sync()
        rev = self.data["revision"]
        self.user["role"] = "developer"
        with self.assertRaises(Denied):
            self.decide()
        self.user["role"] = "operator"
        self.assertEqual(self.decide(verdict="revise"), "revise")
        with self.assertRaises(Denied):
            self.decide(revision=rev)
        with self.access.transaction() as db:
            self.assertEqual(db.execute("SELECT action FROM audit").fetchone()[0], "pilot.spec.revise")

    def test_review_and_report_binding(self):
        self.sync()
        self.decide()
        pr, path = self.implement()
        pr["reviews"][0]["author"]["login"] = "dev"
        self.assertEqual(self.sync()[0]["status"], "review-required")
        pr["reviews"][0]["author"]["login"] = "reviewer"
        self.sync()
        self.decide()
        report = json.loads(path.read_text())
        report.update(extra=True)
        path.write_text(json.dumps(report))
        self.assertEqual(self.sync()[0]["action"], "accept")
        pr["headRefOid"] = "e"*40
        self.assertEqual(self.sync()[0]["status"], "review-required")
        pr["reviews"][0]["commit"]["oid"] = "e"*40
        self.assertEqual(self.sync()[0]["status"], "report-required")

    def test_merge_before_decision(self):
        self.sync()
        self.decide()
        pr, _ = self.implement()
        pr.update(state="MERGED", mergedAt="2026-01-01T10:00:00Z")
        self.assertEqual(self.sync()[0]["status"], "premature-merge")
        self.assertFalse(self.data["complete"])

    def test_wrong_order(self):
        self.advance(0)
        self.advance(1)
        self.pulls["demoexpenses"]["mergedAt"] = "2020-01-01T00:00:00Z"
        self.assertEqual(self.sync()[1]["status"], "order-violation")

    def test_unavailable_and_empty_reason(self):
        self.sync()
        with self.access.transaction() as db, self.assertRaises(ValueError):
            panel(db, self.user, dict(project="demobutton", action="spec", verdict="approve",
                  revision=self.data["revision"], reason=" "), registry())
        self.pulls.clear()
        self.assertEqual(self.sync()[0]["status"], "unavailable")
