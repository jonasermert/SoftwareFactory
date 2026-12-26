"""Phase 187 · Recognizing double binary resources."""
from collections import defaultdict
from .reports import empty

TITLE = "Recognizing double binary resources"
GOAL = "Group images and fonts with the same Git object identifier and identify redundant bytes."


def evaluate(d):
    groups=defaultdict(list)
    for path,value in d.files.items():
        if path.lower().endswith((".png",".jpeg",".jpg",".webp",".gif",".ttf",".otf",".woff2")):
            groups[value["oid"]].append(path)
    return [dict(paths=sorted(paths),redundantBytes=(len(paths)-1)*d.files[paths[0]]["size"])
            for paths in groups.values() if len(paths)>1]


def example(t):
    """Same name for other file content."""
    x=dict(oid="A",size=50)
    d=empty(files={"a/logo.png":x,"b/logo.png":dict(x,oid="B"),"clone.png":x})
    t.assertEqual(evaluate(d)[0]["redundantBytes"],50)
