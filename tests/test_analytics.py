import csv
from datetime import datetime, timezone
from io import StringIO
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase

from scripts.analytics import analyze, export_csv


class AnalyticsTests(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        (self.root / "usage").mkdir()
        self.now = datetime(2026, 1, 1, 12, tzinfo=timezone.utc)

    def add(self, name, usage=None, **extra):
        data = dict(project="softwarefactory", head="a"*40, status="passed",
                    recordedAt="2026-01-01T10:00:00Z")
        data.update(extra)
        path = self.root / (str(name) + ".json")
        path.write_text(json.dumps(data))
        if usage is not None:
            info = dict(project=data["project"], head=data["head"], source="meter", worker="qa")
            info.update(usage)
            (self.root / "usage" / path.name).write_text(json.dumps(info))

    def view(self, unit="day", project=None):
        return analyze(self.root, unit, project, self.now)

    def test_utc_and_future(self):
        self.add(1, recordedAt="2026-01-01T01:00:00+02:00")
        self.add(2, recordedAt="2026-01-01T13:00:00Z")
        self.assertEqual(self.view()["timeline"]["2025-12-31"]["passed"], 1)
        self.assertEqual(self.view()["total"]["runs"], 1)
        self.assertEqual(self.view("week")["timeline"]["2025-12-29"]["runs"], 1)
        self.assertEqual(self.view("month")["timeline"]["2025-12-01"]["runs"], 1)

    def test_window(self):
        self.add(1, recordedAt="2025-12-19T00:00:00Z")
        self.add(2, recordedAt="2025-12-18T23:59:59Z")
        self.assertEqual(self.view()["total"]["runs"], 1)
        self.assertEqual(self.view("month")["total"]["runs"], 2)

    def test_all_files_and_filters(self):
        for i in range(101):
            self.add(i)
        self.add(102, project="demobutton", status="timeout")
        self.assertEqual(self.view()["total"]["runs"], 102)
        self.assertEqual(self.view(project="demobutton")["total"]["timeout"], 1)

    def test_duration_coverage(self):
        self.add(1, steps=[dict(status="passed", seconds=3)])
        self.add(2, steps=[dict(status="passed", seconds=0)])
        self.add(3, steps=[dict(status="failed")], status="failed")
        result = self.view()["total"]
        self.assertEqual((result["timed"], result["averageSeconds"]), (2, 1.5))
        self.assertIsNone(result["EUR"])
        self.assertIsNone(result["utilization"])

    def test_currencies_and_weighting(self):
        self.add(1, dict(currency="EUR", costMicros=0, busySeconds=0, capacitySeconds=10))
        self.add(2, dict(currency="USD", costMicros=30, busySeconds=30, capacitySeconds=30))
        result = self.view()["workers"]["qa"]
        self.assertEqual((result["EUR"], result["USD"], result["costed"]), (0, 30, 2))
        self.assertEqual(result["utilization"], 75)

    def test_invalid_evidence(self):
        for i, bad in enumerate([{"head": "b"*40}, {"source": ""}, {"project": "wrong"},
                                 {"costMicros": False}, {"costMicros": -1}]):
            self.add(i, {"currency": "USD", "costMicros": 1, **bad})
        self.assertIsNone(self.view()["total"]["USD"])
        self.assertEqual(self.view()["total"]["runs"], 5)

    def test_csv_privacy_and_null(self):
        self.add(1, {"notes": "private"}, advice="private", status="blocked")
        output = export_csv(self.view())
        self.assertNotIn("private", output)
        total = next(csv.DictReader(StringIO(output)))
        self.assertEqual(total["blocked"], "1")
        self.assertEqual(total["averageSeconds"], "")
