"""Phase 120 · Check time stamps for consistency."""

from .reports import empty

TITLE = "Check time stamps for consistency"
GOAL = "Show runs with reversed creation, start and end times."


def evaluate(d):
    out=[]
    for r in d.runs:
        times=[r[k] for k in ("created","started","ended") if k in r]
        if times!=sorted(times):
            out.append(dict(run=r["id"],timestamps=times))
    return out


def example(t):
    """A missing end time in the active run."""
    d=empty(runs=[dict(id="ok",created=0,started=2),dict(id="bad",created=2,ended=1)])
    t.assertEqual([x["run"] for x in evaluate(d)],["bad"])
