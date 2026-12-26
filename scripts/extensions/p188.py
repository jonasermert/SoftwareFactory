"""Phase 188 · Inventory Symbolic Links Before Porting."""

from .reports import empty

TITLE = "Inventory Symbolic Links Before Porting"
GOAL = "Show Git link entries without reading the destination paths."


def evaluate(d):
    return sorted(path for path,item in d.files.items() if item["mode"]=="120000")


def example(t):
    """File with a link-like name."""
    d=empty(files={"link":dict(mode="100644"),"real":dict(mode="120000")})
    t.assertEqual(evaluate(d),["real"])
