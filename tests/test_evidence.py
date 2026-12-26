from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase

from scripts.evidence import coverage_summary, fresh_coverage, select_tests, stamp


class EvidenceTests(TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.data = "SF:lib/a.dart\nDA:1,1\nDA:2,0\nend_of_record\n"

    def test_exact_threshold(self):
        self.assertTrue(coverage_summary(self.data, 50)["passed"])
        self.assertFalse(coverage_summary(self.data, 51)["passed"])

    def test_duplicate_records(self):
        second = self.data.replace("2,0", "2,1,checksum")
        self.assertEqual(coverage_summary(self.data + second, 100)["covered"], 2)

    def test_invalid_report(self):
        for text in ("", "DA:1,1", "SF:lib/a.dart\nDA:1,1", self.data.replace("2,0", "2,-1")):
            with self.subTest(text=text), self.assertRaises(ValueError):
                coverage_summary(text, 0)

    def test_stale(self):
        path = self.root / "coverage/lcov.info"
        path.parent.mkdir()
        path.write_text(self.data)
        self.assertTrue(fresh_coverage(self.root, None, 50)["passed"])
        with self.assertRaises(ValueError):
            fresh_coverage(self.root, stamp(path), 50)

    def test_widget_suites(self):
        for name in ("test/cards_golden_test.dart", "test/accessibility/menu_test.dart"):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.touch()
        steps = select_tests(self.root, ["golden", "accessibility", "golden"])
        self.assertEqual(len(steps), 2)
        self.assertEqual(steps[0][1], ["flutter", "test", "test/cards_golden_test.dart"])

    def test_device_required(self):
        folder = self.root / "integration_test"
        folder.mkdir()
        (folder / "checkout_test.dart").touch()
        for device in (None, "all", "--help"):
            with self.assertRaises(ValueError):
                select_tests(self.root, ["integration"], device)
        self.assertIn("emulator-5554", select_tests(self.root, ["integration"], "emulator-5554")[0][1])

    def test_missing_suite(self):
        with self.assertRaises(ValueError):
            select_tests(self.root, ["golden"])

    def test_line_totals_are_local_to_each_record(self):
        first = self.data.replace("end_of_record", "LF:2\nLH:1\nend_of_record")
        second = ("TN:repeat\nSF:lib/a.dart\nDA:2,1,checksum\nBRDA:2,0,0,1\n"
                  "BRF:1\nBRH:1\nLH:1\nLF:1\nend_of_record\n")
        for text in (first + second, second + first, first + second + first):
            self.assertEqual(coverage_summary(text, 100)["percent"], 100)
        with self.assertRaises(ValueError):
            coverage_summary(first.replace("LH:1", "LH:2") + second, 0)

    def test_invalid_line_totals(self):
        for totals in ("LF:3", "LH:2", "LF:2\nLF:2", "LH:1\nLH:1", "LF:-2",
                       "LH:", "LH:+1", "LF:2.0", "LH:1,2"):
            with self.subTest(totals=totals), self.assertRaises(ValueError):
                coverage_summary(self.data.replace("end_of_record", totals + "\nend_of_record"), 0)
        for text in ("LF:2\n" + self.data, self.data + "LH:1\n"):
            with self.subTest(text=text), self.assertRaises(ValueError):
                coverage_summary(text, 0)

    def test_generated_line_counts_and_missing_miss(self):
        for size in range(1, 13):
            for hits in range(size + 1):
                rows = "".join(f"DA:{n},{int(n <= hits)}\n" for n in range(1, size + 1))
                data = f"SF:file.dart\n{rows}LF:{size}\nLH:{hits}\nend_of_record\n"
                with self.subTest(size=size, hits=hits):
                    result = coverage_summary(data, 75)
                    self.assertEqual(result["passed"], 4 * hits >= 3 * size)
                    if 0 < hits < size:
                        with self.assertRaises(ValueError):
                            coverage_summary(data.replace(f"DA:{size},0\n", ""), 0)
