"""Phase 174 · Invent Flutter Platform Folders."""

from .reports import empty

TITLE = "Invent Flutter Platform Folders"
GOAL = "Vorhandene Zielplattformen an charakteristischen Projekteinstiegen erkennen."


def evaluate(d):
    markers=dict(android=["android/app/build.gradle","android/app/build.gradle.kts"],ios=["ios/Runner/Info.plist"],
                 macos=["macos/Runner/Info.plist"],web=["web/index.html"],linux=["linux/CMakeLists.txt"],windows=["windows/CMakeLists.txt"])
    return [dict(platform=k,entry=next((x for x in paths if x in d.files),None)) for k,paths in markers.items()] if d.files else []


def example(t):
    """Empty Android folder without buildfile."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.files={"android/README":{},"web/index.html":{}}
    t.assertEqual([x["platform"] for x in evaluate(d) if x["entry"]],["web"])
