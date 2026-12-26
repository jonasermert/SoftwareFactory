"""Phase 178 · Detecting persistent packet overrides."""

from .reports import empty

TITLE = "Detecting persistent packet overrides"
GOAL = "View overrides in the main manifest and separate override file together."


def evaluate(d):
    out=sorted((d.spec.get("dependency_overrides") or {}).keys())
    if "pubspec_overrides.yaml" in d.files:
        out.append("pubspec_overrides.yaml")
    return out


def example(t):
    """Both mechanisms simultaneously."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.spec["dependency_overrides"]={"foo":"1.0.0"}
    d.files["pubspec_overrides.yaml"]={}
    t.assertEqual(evaluate(d),["foo","pubspec_overrides.yaml"])
