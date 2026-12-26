"""Phase 172 · Checking font files in the Flutter Manifesto."""

from .reports import empty

TITLE = "Checking font files in the Flutter Manifesto"
GOAL = "Name missing font assets per family."


def evaluate(d):
    out=[]
    for family in d.spec.get("flutter",{}).get("fonts",[]):
        for entry in family["fonts"]:
            path=entry["asset"]
            if path not in d.files:
                out.append(dict(family=family["family"],missing=path if not path.startswith("/") and ".." not in path else "Path invalid"))
    return out


def example(t):
    """An existing and missing scripture."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.spec["flutter"]["fonts"]=[dict(family="A",fonts=[dict(asset="a"),dict(asset="b")])]
    d.files["a"]={}
    t.assertEqual(evaluate(d),[dict(family="A",missing="b")])
