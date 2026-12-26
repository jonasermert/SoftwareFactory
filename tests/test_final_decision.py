from datetime import datetime, timezone
from importlib import import_module
import json

from scripts.acceptance import PACKS
from scripts.extensions.common import digest, now
from scripts.ops_core import Records
from test_phase52 import Fixture


class Decision(Fixture):
    def request(self, op="", status=200, raw=None):
        fields = {"JSON":json.dumps(self.data) if raw is None else raw} if op=="propose" else {"Reason":"review-9"}
        result = self.ops(op,getattr(self,"ref",""),fields,page="final_decision",status=status)
        if status==200:
            card = result["cards"][0]
            self.ref = card["actions"][0]["ref"]
            return json.loads(card["export"])

    def setUp(self):
        super().setUp()
        for path in ("install.md","operations.md"):
            (self.repo/path).write_text("Instructions",encoding="utf-8")
        self.git("add",".")
        self.commit()
        self.head = self.request()["commit"]
        self.clock = now()
        def stamp(delta):
            return datetime.fromtimestamp(self.clock+delta,timezone.utc).isoformat()
        target = dict(commit=self.head,mode="real",passed=True,reference="log-3",
                      limits="local",rollback="restore-2",rollbackTested=True,risks=[],
                      checkedAt=stamp(-15),validUntil=stamp(1200))
        cost = dict(sample="notes",workMinutes=10,waitMinutes=2,reworkMinutes=1)
        self.data = dict(schema="factory.candidate.v1",commit=self.head,decision="release",
                         rationale="reference",installationGuide="install.md",operationsGuide="operations.md",
                         phase500=cost,current=dict(cost,waitMinutes=1),platforms=dict(web=target),
                         required=["web"],criteria=[221],scopeReason="isolated fixture",reviewer="injected")
        with self.store.access.transaction() as db:
            records = Records(db,"softwarefactory")
            review = dict(actor="second",time=self.clock,accepted=True)
            base = dict(author="first",commit=self.head,time=self.clock,review=review)
            records.save("rehearsal","latest",dict(base,sha256="b"*64))
            records.save("phase_review","221",[dict(base,phase=221,submitted=self.clock,
                        review=dict(reviewer="second",accepted=True,at=self.clock))])
            for key in PACKS:
                case = import_module("scripts.acceptance."+key).CASES[0]
                self.data["criteria"].append(case["phase"])
                records.save("proof_"+key,str(case["phase"]),[dict(base,phase=case["phase"],
                    issue=case["issue"],contract=digest(case))])

    def back(self):
        self.send("account",action="logout")
        self.send("login",name="admin",password=self.password)
        self.request()

    def test_account_bound_approval(self):
        state = self.request("propose")
        self.assertNotIn("reviewer",state["record"]["candidate"])
        self.assertEqual(state["assessment"]["delta"]["totalMinutes"],-1)
        self.request("endorse",400)
        self.request("release",400)
        self.reviewer()
        state = self.request("endorse")["assessment"]
        self.assertTrue(state["ready"],state["blockers"])
        self.request("release",403)
        self.back()
        final = self.request("release")["record"]["final"]
        self.assertEqual(final["approved"],["web"])
        self.request("stop",400)
        self.commit()
        self.assertEqual(self.request()["status"],"No current proposal")

    def test_gaps_and_fallback(self):
        self.data["required"].append("windows")
        self.data["criteria"].remove(221)
        self.data["operationsGuide"]="missing.md"
        self.data["platforms"]["web"].update(rollbackTested=False,risks=[dict(owner="unknown",state="open")])
        state = self.request("propose")["assessment"]
        self.assertIn("web-risk-1-account",state["blockers"])
        self.assertIn("operationsGuide-file",state["blockers"])
        self.assertIn("stage-208",state["blockers"])
        self.assertIn("rollback",state["platforms"][0]["blockers"])
        self.assertIn("platform-missing",state["platforms"][1]["blockers"])
        self.request("release",400)
        self.assertEqual(self.request("rework")["record"]["final"]["approved"],[])

    def test_replacement_invalidates_review(self):
        self.request("propose")
        self.reviewer()
        self.request("endorse")
        self.back()
        with self.store.access.transaction() as db:
            r = Records(db,"softwarefactory")
            r.save("rehearsal","latest",dict(r.get("rehearsal","latest"),sha256="a"*64))
        self.request("release",400)
        self.assertIn("review-stale",self.request()["assessment"]["blockers"])
        self.request("release",400)
        self.assertEqual(self.request("stop")["record"]["final"]["approved"],[])

    def test_duplicate_and_wrong_commit(self):
        self.request("propose",400,'{"commit":1,"commit":2}')
        self.data["commit"]="0"*40
        self.request("propose",400)

    def test_full_scope(self):
        self.data.pop("criteria")
        state = self.request("propose")["assessment"]
        self.assertEqual(len(state["proof"]["checks"]),822)
        self.assertIn("phase-990",state["blockers"])
        self.request("release",400)

    def test_expired_evidence_and_rejected_proposal(self):
        with self.store.access.transaction() as db:
            r = Records(db,"softwarefactory")
            item = r.get("proof_hosts","44")[0]
            r.save("proof_hosts","44",[dict(item,time=self.clock-31*86400)])
        proof = self.request("propose")["assessment"]["proof"]
        self.assertEqual(proof["checks"][0]["status"],"expired")
        self.reviewer()
        self.request("reject")
        self.back()
        self.request("release",400)
