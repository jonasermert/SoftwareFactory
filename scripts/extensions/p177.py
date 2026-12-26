"""Phase 177 · Detect local packet sources before handover."""

from .reports import empty

TITLE = "Detect local packet sources before handover"
GOAL = "Report path dependencies in regular and development dependencies without path indication."


def evaluate(d):
    return [dict(section=section,package=key) for section in ("dependencies","dev_dependencies")
            for key,v in (d.spec.get(section) or {}).items() if isinstance(v,dict) and "path" in v]


def example(t):
    """Repressing Absolute Path as a result."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.spec["dependencies"]={"foo":{"path":"/private/path"}}
    t.assertEqual(evaluate(d),[dict(section="dependencies",package="foo")])
    t.assertNotIn("private",str(evaluate(d)))
