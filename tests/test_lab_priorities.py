import json
import unittest
from types import SimpleNamespace
from unittest.mock import patch

from scripts.extensions.lab import review


class PriorityTests(unittest.TestCase):
    def test_all_phases_and_deterministic_order(self):
        statuses = dict.fromkeys(range(208, 501), "open")
        gaps = review.priorities(statuses)
        self.assertEqual(len(gaps), 293)
        self.assertEqual({g["phase"] for g in gaps}, set(statuses))
        self.assertEqual(gaps[0]["phase"], 208)
        self.assertEqual(gaps, review.priorities(dict(reversed(statuses.items()))))
        self.assertEqual(review.priorities(dict.fromkeys(statuses, "verified")), [])

    def test_returned_work_first_then_impact_and_freshness(self):
        statuses = dict.fromkeys(range(208, 501), "verified")
        statuses.update({211: "open", 214: "Review pending", 212: "expired",
                         213: "different commit", 271: "open", 311: "Changes requested"})
        gaps = review.priorities(statuses)
        self.assertEqual([(g["phase"], g["priority"]) for g in gaps],
                         [(311, 1), (271, 1), (213, 2), (212, 2), (211, 3), (214, 3)])

    def test_panel_exports_current_project_only_and_never_approves(self):
        row = dict(phase=208, commit="a", submitted=0, review={"accepted": True},
                   author="demo", scope="web", reference="example", result="ok")
        c = SimpleNamespace(key="pilot", user={"name": "reader"}, operator=False,
                            op=None, all=lambda kind: [[row]], get=lambda *a: [row])
        for head, clock, expected in [
            ("a", review.MAX_AGE, None), ("a", review.MAX_AGE + 1, "expired"),
            ("b", 1, "different commit"), (None, 1, "different commit")]:
            with self.subTest(head=head, clock=clock), patch.object(
                    review, "checkout", return_value=(None, head)), patch.object(
                    review, "now", return_value=clock):
                cards = list(review.panel(c))
                data = json.loads(cards[0]["export"])
                gaps = {g["phase"]: g["status"] for g in data["priorities"]}
                self.assertEqual(gaps.get(208), expected)
                self.assertEqual(len(gaps), 292 if expected is None else 293)
                self.assertIsNone(data["release"])
                self.assertEqual(len(cards[1]["lines"]), 6)
                self.assertFalse(any(card["actions"] for card in cards))
