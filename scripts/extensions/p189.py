"""Phase 189 · Reconcile submodules and declaration."""

from .reports import empty

TITLE = "Reconcile submodules and declaration"
GOAL = "Match Gitlinks with existing .gitmodules file and report unclear assignment."


def evaluate(d):
    links=sorted(k for k,v in d.files.items() if v["mode"]=="160000")
    file=d.files.get(".gitmodules")
    if not links and not file:
        return []
    return [dict(entries=links,manifest=bool(file and file["mode"]=="100644"),
                 status="Checking for assignment manually" if file and links else "Not allocated")]


def example(t):
    """Gitlink without a manifest."""
    d=empty(files={"plugin":dict(mode="160000")})
    t.assertFalse(evaluate(d)[0]["manifest"])
