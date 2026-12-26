import json
from unittest.mock import patch
from scripts.extensions.common import digest
from test_phase52 import Fixture


class Review(Fixture):
    def board(self, op="", ref="", status=200, **fields):
        response = self.ops(op,ref,fields,"phase_review",status)
        if status==200:
            return json.loads(response["cards"][0]["export"])

    def submit(self):
        head = self.board()["commit"]
        result = self.board("submit",commit=head,Phase="221",Evidence="run",Environment="web",Observation="test")
        return digest(result["latest"]["221"]),dict(commit=head,Phase="221",Reason="ok")

    def test_accounts_and_head(self):
        token,fields = self.submit()
        self.board("accept",token,400,**fields)
        self.reviewer()
        self.board("accept","stale",400,**fields)
        out = self.board("accept",token,**fields)
        self.assertEqual(out["status"]["221"],"verified")
        self.assertIsNone(out["release"])
        self.board("accept",token,400,**fields)
        self.commit()
        self.assertEqual(self.board()["status"]["221"],"different commit")
        self.board("submit",status=400,**fields)

    def test_reject_expire(self):
        token,fields = self.submit()
        self.reviewer()
        self.assertEqual(self.board("reject",token,**fields)["status"]["221"],"Changes requested")
        self.submit()
        with patch("scripts.extensions.lab.review.now",return_value=10**11):
            self.assertEqual(self.board()["status"]["221"],"expired")

    def test_read_only(self):
        token,fields = self.submit()
        self.reviewer(role="viewer")
        self.board("accept",token,403,**fields)
