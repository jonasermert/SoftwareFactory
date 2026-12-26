"""Phase 186 · Localize large git objects."""

from .reports import empty

TITLE = "Localize large git objects"
GOAL = "Determine files over five MiB by size with relative path."


def evaluate(d):
    out=[dict(path=k,bytes=v["size"]) for k,v in d.files.items() if v["size"]>5*1024**2]
    return sorted(out,key=lambda r:-r["bytes"])


def example(t):
    """Limit and one byte above."""
    d=empty(files={"a":{"size":5242880},"b":{"size":5242881}})
    t.assertEqual([r["path"] for r in evaluate(d)],["b"])
