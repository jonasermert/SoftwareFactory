"""Phase 175 · Mapping Flutter test species."""

from .reports import empty

TITLE = "Mapping Flutter test species"
GOAL = "test files in test and integration_test getrennt erfassen."


def evaluate(d):
    return [dict(kind=folder,tests=sorted(k for k in d.files if k.startswith(folder+"/") and k.endswith("_test.dart")))
            for folder in ("test","integration_test")] if d.files else []


def example(t):
    """Ignore help files and sample folders."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.files={k:{} for k in ["test/mock.dart","test/foo_test.dart","example/test/a_test.dart"]}
    t.assertEqual(evaluate(d)[0]["tests"],["test/foo_test.dart"])
