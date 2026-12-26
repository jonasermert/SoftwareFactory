"""Phase 152 · Cost without measurement."""

from .reports import empty

TITLE = "Cost without measurement"
GOAL = "Report orders settled at unknown cost by currency."


def evaluate(d):
    return [dict(run=x["run"],currency=x["currency"]) for x in d.usage if not x["reserved"] and x["cents"] is None]


def example(t):
    """Separating real zero costs from missing values."""
    j=dict(id="j",task=7,version=1,checks=["commit"],state="passed",parent="",started=0)
    x=dict(run="j",seconds=8,cents=0,currency="EUR",reserved=False)
    d=empty(usage=[x,dict(x,run="other",cents=None)])
    t.assertEqual(evaluate(d),[dict(run="other",currency="EUR")])
