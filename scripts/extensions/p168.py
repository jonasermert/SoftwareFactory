"""Phase 168 · Runs on revoked computers."""

from .reports import empty

TITLE = "Runs on revoked computers"
GOAL = "Detecting active jobs without confirmed computer binding."


def evaluate(d):
    from scripts.ops_core import ACTIVE
    return [dict(run=j["id"],node=j["node"],binding=d.pairs.get(j["node"],"missing")) for j in d.runs
            if j.get("node") and j["state"] in ACTIVE and d.pairs.get(j["node"])!="connected"]


def example(t):
    """Revocation during an check."""
    x=dict(id="x",node="a",state="remote",until=300)
    d=empty(runs=[x],pairs={"a":"revoked"})
    t.assertEqual(evaluate(d)[0]["binding"],"revoked")
