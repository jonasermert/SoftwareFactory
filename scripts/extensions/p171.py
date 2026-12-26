"""Phase 171 · Check Flutter assets for missing files."""

from .reports import empty

TITLE = "Check Flutter assets for missing files"
GOAL = "Check local files and folders declared in pubspec against the Git tree."


def evaluate(d):
    missing=[]
    for entry in d.spec.get("flutter",{}).get("assets",[]):
        path=entry.get("path") if isinstance(entry,dict) else entry
        if not path or path.startswith("/") or ".." in path.split("/"):
            missing.append("Check the path manually")
        elif path.endswith("/"):
            if not any(k.startswith(path) and "/" not in k[len(path):] for k in d.files):
                missing.append(path)
        elif path not in d.files:
            missing.append(path)
    return missing


def example(t):
    """Directory with only nested files."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.spec["flutter"]["assets"]=["icons/","logo.png"]
    d.files={"icons/dark/a.png":{},"logo.png":{}}
    t.assertEqual(evaluate(d),["icons/"])
