import json
from test_phase52 import Fixture
from scripts.acceptance.hosts import CASES


class Evidence(Fixture):
    def page(self, op="", fields=None, status=200):
        return self.ops(op, "44", fields, "proof_hosts", status)

    def test_all_host_criteria(self):
        cards = self.page()["cards"][1:]
        self.assertEqual(len(cards), 39)
        for card, case in zip(cards, CASES, strict=True):
            self.assertEqual(len(case["checks"]), 3)
            # The numbers belong to the private archive, not to this repository.
            self.assertNotIn("url", card)
            self.assertEqual(json.loads(card["export"])["case"], case)

    def test_binding_and_review(self):
        start = self.page()["cards"][1]["actions"][0]
        body = dict(start["fixed"], Environment="ARM64", Evidence="run-1")
        self.page("record", body, 400)
        body.update({f"Check {i}": f"Result {i}" for i in (1, 2, 3)})
        result = self.page("record", body)
        self.assertFalse(result["cards"][1]["actions"])
        self.page("record", body, 400)
        self.reviewer()
        review = dict(self.page()["cards"][1]["actions"][0]["fixed"], Reason="Documentation examined")
        final = self.page("verify", review)
        data = json.loads(final["cards"][0]["export"])
        self.assertIsNone(data["release"])
        self.assertEqual(data["status"]["44"], "confirmed")
        self.page("verify", review, 400)
        self.commit()
        self.assertIn("Re-test", self.page()["cards"][1]["title"])

    def test_viewer(self):
        self.reviewer(role="viewer")
        self.assertFalse(self.page()["cards"][1]["actions"])
        self.page("record", {}, 403)

    def test_strict_measurements(self):
        from scripts.acceptance.run import matches, unique
        self.assertFalse(matches({"count":True},{"count":1}))
        self.assertFalse(matches({"count":-1},{"count":1}))
        self.assertFalse(matches({"count":float("inf")},{"count":1.0}))
        self.assertFalse(matches({"extra":1},{"count":1}))
        self.assertFalse(matches([""],["ok"]))
        with self.assertRaises(ValueError):
            json.loads('{"count":1,"count":2}', object_pairs_hook=unique)
