"""Phase 185 · Recognize versioned build outputs."""
from collections import Counter
from .reports import empty

TITLE = "Recognize versioned build outputs"
GOAL = "Checked-in Flutter, Gradle and Node build directories by area count."


def evaluate(d):
    areas={"build",".dart_tool",".gradle","node_modules"}
    counts=Counter()
    for path in d.files:
        for index,key in enumerate(path.split("/")[:-1]):
            if key in areas:
                counts["/".join(path.split("/")[:index+1])]+=1
                break
    return [dict(folder=k,files=n) for k,n in counts.most_common()]


def example(t):
    """Normal source directory next to build output."""
    d=empty(files={"android/.gradle/a":{},"lib/build.dart":{}})
    t.assertEqual(evaluate(d),[dict(folder="android/.gradle",files=1)])
