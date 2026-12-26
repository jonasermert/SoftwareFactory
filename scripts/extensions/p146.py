"""Phase 146 · Review without test reference."""

from .reports import empty

TITLE = "Review without test reference"
GOAL = "Find local review releases without usable test proof."


def evaluate(d):
    return [dict(task=v["task"],version=v["version"]) for v in d.votes
            if v["stage"]=="review" and v["verdict"]=="approve" and not v["evidence"].strip()]


def example(t):
    """Treat spaces as missing."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(votes=[dict(v,stage="review",evidence=" ")])
    t.assertEqual(len(evaluate(d)),1)
