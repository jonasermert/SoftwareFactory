"""Phase 176 · Check package examples for completeness."""

from .reports import empty

TITLE = "Check package examples for completeness"
GOAL = "For Flutter packages Manifest, Entry and own tests of the example check."


def evaluate(d):
    if not d.spec or "lib/main.dart" in d.files:
        return []
    items={"manifest":"example/pubspec.yaml" in d.files,"entry":"example/lib/main.dart" in d.files,
           "tests":any(k.startswith("example/test/") and k.endswith("_test.dart") for k in d.files)}
    return [dict(package=d.spec["name"],missing=[k for k,v in items.items() if not v])]


def example(t):
    """Example with Manifesto without Entry."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.files={"example/pubspec.yaml":{}}
    t.assertEqual(evaluate(d)[0]["missing"],["entry","tests"])
