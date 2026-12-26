"""Phase 180 · Check app metadata before packet delivery."""
import re
from .reports import empty

TITLE = "Check app metadata before packet delivery"
GOAL = "Check version, SDK specification and publish protection of the app manifest."


def evaluate(d):
    if "lib/main.dart" not in d.files:
        return []
    issues=[]
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:[-+][\w.+-]+)?",str(d.spec.get("version",""))):
        issues.append("Version missing or unclear")
    if not (d.spec.get("environment") or {}).get("sdk"):
        issues.append("SDK specification missing")
    if d.spec.get("publish_to")!="none":
        issues.append("Checking publication protection")
    return issues


def example(t):
    """Missing publish_to with valid version."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.spec.update(version="1.0.0+1",environment={"sdk":"^3.0.0"})
    d.files["lib/main.dart"]={}
    t.assertEqual(evaluate(d),["Checking publication protection"])
