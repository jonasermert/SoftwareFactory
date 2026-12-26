import json
from subprocess import TimeoutExpired
from unittest import TestCase
from unittest.mock import patch

from scripts.github_view import GithubView, QUERY
from scripts.projects import registry


class GithubTests(TestCase):
    def setUp(self):
        self.key = "softwarefactory"
        self.view = GithubView(registry(), [self.key, "unknown"])
        ticket = dict(number=31, title="Board", state="MERGED", isDraft=False,
                      reviewDecision=None, headRefOid="a" * 40, updatedAt="2026-12-18")
        commit = dict(oid="b" * 40, messageHeadline="Board", committedDate="2026-12-18")
        self.repo = dict(nameWithOwner="jonasermert/softwarefactory",
                         pullRequests=dict(nodes=[ticket]), issues=dict(nodes=[]),
                         defaultBranchRef=dict(name="main", target=dict(history=dict(nodes=[commit]))))
        cli = patch("scripts.github_view.subprocess.check_output")
        self.call = cli.start()
        self.addCleanup(cli.stop)
        self.call.side_effect = lambda *a, **kw: json.dumps({"data": {"repository": self.repo}})

    def test_summary(self):
        result = self.view.get(self.key)
        self.assertEqual(result["pulls"][0]["review"], "UNKNOWN")
        self.assertEqual(result["pulls"][0]["sha"], "a" * 40)
        self.assertEqual(result["commits"][0]["sha"], "b" * 40)
        self.assertEqual(self.call.call_args.args[0][:5], ["gh", "api", "--hostname", "github.com", "graphql"])
        self.assertTrue(QUERY.strip().startswith("query "))
        self.assertNotIn("mutation", QUERY.lower())

    def test_disabled_and_unknown(self):
        for key in ["unknown", "demobutton", "../", None, []]:
            self.assertEqual(self.view.get(key), {"status": "disabled"})
        self.call.assert_not_called()

    def test_empty_repository(self):
        self.repo["defaultBranchRef"] = None
        self.assertEqual(self.view.get(self.key)["commits"], [])

    def test_identity(self):
        self.repo["nameWithOwner"] = "other/project"
        self.assertEqual(self.view.get(self.key), {"status": "unavailable"})

    def test_partial_response(self):
        self.call.side_effect = None
        self.call.return_value = json.dumps({"errors": ["private"], "data": {"repository": self.repo}})
        self.assertEqual(self.view.get(self.key), {"status": "unavailable"})

    def test_cache_timeout_and_recovery(self):
        with patch("scripts.github_view.monotonic", return_value=1) as clock:
            first = self.view.get(self.key)
            self.assertEqual(self.view.get(self.key), first)
            self.call.assert_called_once()
            clock.return_value = 65
            with patch("scripts.github_view.read_repository", side_effect=TimeoutExpired("private", 8)):
                self.assertEqual(self.view.get(self.key), {**first, "status": "stale"})
            clock.return_value = 130
            self.assertEqual(self.view.get(self.key)["status"], "ok")
