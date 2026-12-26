"""Phase 182 · Unicode Collisions in the Git Tree."""
from collections import defaultdict
import unicodedata
from .reports import empty

TITLE = "Unicode Collisions in the Git Tree"
GOAL = "Compare file names after NFC normalization."


def evaluate(d):
    groups=defaultdict(list)
    for path in d.files:
        groups[unicodedata.normalize("NFC",path)].append(path)
    return [sorted(v) for v in groups.values() if len(v)>1]


def example(t):
    """Two canonically identical spellings."""
    d=empty(files={"ü.txt":{},"u\u0308.txt":{}})
    t.assertEqual(len(evaluate(d)),1)
