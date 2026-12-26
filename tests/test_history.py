from pathlib import Path
import json
from tempfile import TemporaryDirectory
from unittest import TestCase

from scripts.history import reports, summarize, cli_rows


class HistoryTests(TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.row = dict(status="failed", project="demo", recordedAt="2026-12-01T12:00:00Z")

    def add(self, name, **kwargs):
        (self.root / (name + ".json")).write_text(json.dumps({**self.row, **kwargs}))

    def test_limit_after_sort(self):
        for i in range(105):
            self.add(f"z{i}")
        self.add("a", recordedAt="2026-12-01T14:01:00+02:00", head="a"*40)
        rows = reports(self.root)
        self.assertEqual(len(rows), 100)
        self.assertEqual(rows[0]["head"], "a"*12)
        self.assertEqual(max(cli_rows(self.root))[2]["head"], "a"*40)

    def test_filter_and_corruption(self):
        self.add("a")
        self.add("b", project="second", status="passed")
        self.add("c", recordedAt="invalid")
        self.assertEqual(len(list(cli_rows(self.root, "demo", "failed"))), 1)
        self.assertEqual(len(list(cli_rows(self.root, "demo", "passed"))), 0)

    def test_public_details(self):
        self.add("a", steps=[dict(status="failed", seconds=1.5, exit_code=1,
                  argv=["flutter","test","secret"])], advice="secret", diagnosis="test",
                  coverage=dict(covered=2, total=3, minimum=80))
        row = reports(self.root)[0]
        self.assertEqual(row["coverage"]["percent"], 66.67)
        self.assertEqual(row["seconds"], 1.5)
        self.assertEqual(row["steps"][0]["exitCode"], 1)
        self.assertNotIn("secret", json.dumps(row))
        self.assertNotIn("file", row)

    def test_invalid_measurements(self):
        _, row = summarize(dict(self.row, steps=[{"status":"blocked","seconds":float("nan")}],
                                coverage=dict(covered=9,total=5,minimum=100)))
        self.assertNotIn("seconds", row)
        self.assertNotIn("coverage", row)
