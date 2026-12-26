"""Phase 181 · Check capitalization of file names."""
from collections import defaultdict
from .reports import empty

TITLE = "Check capitalization of file names"
GOAL = "Finding file paths that collide on systems without capitalization."


def evaluate(d):
    groups=defaultdict(list)
    for path in d.files:
        groups[path.casefold()].append(path)
    return [sorted(v) for v in groups.values() if len(v)>1]


def example(t):
    """Two files in different directories without conflict."""
    d=empty(files={"lib/A.dart":{},"lib/a.dart":{},"test/a.dart":{}})
    t.assertEqual(evaluate(d),[["lib/A.dart","lib/a.dart"]])
