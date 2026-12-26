"""Contract shared by the Windows and Web report buttons."""
import json
import unittest
from types import SimpleNamespace
from unittest.mock import patch

from scripts.extensions import sections, reports


class AnalysisExports(unittest.TestCase):
    def setUp(self):
        self.context = SimpleNamespace(key="alpha", op=None)
        self.pages = sections()

    def cards(self, group, **values):
        snapshot = reports.empty(project=self.context.key, group=group, **values)
        handler = self.pages[f"reports{group}"][1]
        with patch.object(reports, "data", return_value=snapshot) as read:
            cards = list(handler(self.context))
            read.assert_called_once_with(self.context, group)
        return cards

    def test_all_registered_exports_with_empty_input(self):
        seen = set()
        for group in range(10):
            cards = self.cards(group)
            self.assertEqual(len(cards), 10)
            for card in cards:
                with self.subTest(title=card["title"]):
                    doc = json.loads(card["export"])
                    number = doc["phase"]
                    self.assertEqual(doc["schema"], "factory.analysis.v1")
                    self.assertEqual(doc["project"], "alpha")
                    self.assertEqual((number - 101) // 10, group)
                    self.assertTrue(card["title"].startswith(str(number)))
                    self.assertIsInstance(doc["items"], list)
                    self.assertTrue(doc["status"])
                    self.assertTrue(doc["emptySources"])
                    seen.add(number)
        self.assertEqual(seen, set(range(101, 201)))

    def test_export_is_not_truncated_to_preview(self):
        tasks = [dict(id=i, priority="high", state="todo", archived=False,
                      checklist=[], dependsOn=[]) for i in range(65)]
        card = self.cards(0, tasks=tasks)[0]
        self.assertEqual(len(json.loads(card["export"])["items"]), 65)
        self.assertLess(len(card["lines"]), 65)

    def test_bad_record_does_not_hide_other_reports(self):
        cards = self.cards(0, tasks=[dict(id=4, priority="bad", state="todo",
                                         archived=False, checklist=[], dependsOn=[])])
        self.assertNotIn("export", cards[0])
        self.assertEqual(json.loads(cards[2]["export"])["items"], [[4]])

    def test_present_input_without_findings(self):
        card = self.cards(0, tasks=[dict(id=1, priority="normal", state="done",
                                       archived=False, checklist=[], dependsOn=[])])[0]
        doc = json.loads(card["export"])
        self.assertEqual(doc["emptySources"], [])
        self.assertEqual(doc["status"], "No findings")
