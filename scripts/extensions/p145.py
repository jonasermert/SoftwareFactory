"""Phase 145 · Check the four-eye principle."""

from .reports import empty

TITLE = "Check the four-eye principle"
GOAL = "Compare historical decisions with the original export account and identify unexplained identities."


def evaluate(d):
    out=[]
    for vote in d.votes:
        ref=f"{vote['task']}/v{vote['version']}"
        author=d.authors.get(ref)
        if not author or author==vote["actor"]:
            out.append(dict(ref=ref,stage=vote["stage"],reason="Author is missing" if not author else "Examining self-decision"))
    return out


def example(t):
    """Missing author’s document."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(votes=[dict(v,actor="a")])
    t.assertEqual(evaluate(d)[0]["reason"],"Author is missing")
    d.authors={"1/v2":"b"}
    t.assertFalse(evaluate(d))
