import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from unittest import TestCase
import yaml

from scripts.campaign import plan, readiness, stage, status
from scripts.policy import ROOT
from scripts.quality import plan as checks


class CampaignTests(TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.path = self.root / "plan.yaml"
        self.data = yaml.safe_load((ROOT / "campaigns/example.yaml").read_text())
        for i, change in enumerate(self.data["changes"]):
            change.update(pr=i + 1, report=f"run{i}.json")
        self.path.write_text(yaml.safe_dump(self.data))
        self.items = plan(self.path)

    def test_graph(self):
        self.assertEqual(self.items[0]["project"], "demobutton")
        for deps in (["demoexpenses"], ["unknown"], ["demobutton"]):
            self.data["changes"][0]["after"] = deps
            self.path.write_text(yaml.safe_dump(self.data))
            with self.assertRaises(ValueError):
                plan(self.path)

    def test_worktree(self):
        repo = self.root / "repo"
        repo.mkdir()
        def git(*args):
            return subprocess.check_output(["git", "-C", str(repo), *args], text=True)
        git("init", "-q", "-b", "main")
        git("remote", "add", "origin", "https://github.com/sample_apps/demobutton.git")
        for name in ("lib/demo_button.dart", "example/pubspec.yaml", "example/lib/main.dart"):
            file = repo / name
            file.parent.mkdir(parents=True, exist_ok=True)
            file.touch()
        (repo / "pubspec.yaml").write_text("name: demo_button\ndependencies:\n  flutter: {sdk: flutter}\n")
        git("add", ".")
        git("-c", "user.name=Test", "-c", "user.email=test@localhost", "commit", "-qm", "base")
        output = self.root / "new"
        result = stage(self.items[0], repo, output)
        self.assertIn("Layout frame", Path(result["spec"]).read_text())
        self.assertEqual(git("status", "--porcelain"), "")
        with self.assertRaises(ValueError):
            stage(self.items[0], repo, output)

    def pr(self, item):
        return dict(number=item["pr"], state="OPEN", isDraft=False, isCrossRepository=False,
                    baseRefName="main", headRefName=item["branch"], headRefOid="a"*40, url="example",
                    reviews=[dict(state="APPROVED", author={"login": "reviewer"}, commit={"oid": "a"*40})])

    def test_evidence_and_reviews(self):
        item = self.items[0]
        pr = self.pr(item)
        self.assertEqual(readiness(item, pr, {}), "report-required")
        self.assertEqual(readiness(item, dict(pr, headRefOid="b"*40), {}), "review-required")
        self.assertEqual(readiness(item, dict(pr, isCrossRepository=True), {}), "wrong-target")
        self.assertEqual(readiness(item, dict(pr, isDraft=True), {}), "closed-or-draft")

    def test_order_and_current_report(self):
        item = self.items[1]
        report = dict(head="a"*40, status="passed", project=item["project"],
                      repository=item["repository"], coverage={"passed": True, "covered": 8, "total": 10, "minimum": 0},
                      steps=[dict(status="passed", exit_code=0, argv=cmd, cwd=cwd)
                             for cwd, cmd in checks(item["project"])])
        (self.root / item["report"]).write_text(json.dumps(report))
        self.assertEqual(status(self.items, self.root, self.pr)[item["project"]]["status"], "waiting")
        def read(i):
            return dict(self.pr(i), state="MERGED" if i["pr"] == 1 else "OPEN")
        self.assertEqual(status(self.items, self.root, read)[item["project"]]["status"], "ready-for-human")

    def test_out_of_order_merge(self):
        def read(i):
            return dict(self.pr(i), state="MERGED" if i["pr"] == 2 else "OPEN")
        self.assertEqual(status(self.items, self.root, read)["demoexpenses"]["status"], "order-violation")
