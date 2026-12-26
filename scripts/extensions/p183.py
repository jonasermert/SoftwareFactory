"""Phase 183 · Checking Windows-compatible path segments."""
import re
from .reports import empty

TITLE = "Checking Windows-compatible path segments"
GOAL = "Report reserved device names and unauthorized end characters."


def evaluate(d):
    out=[]
    for path in d.files:
        for segment in path.split("/"):
            if re.fullmatch(r"(?i)(?:con|prn|aux|nul|com[1-9]|lpt[1-9])",segment.split(".")[0].strip()) or segment.endswith((" ",".")):
                out.append(dict(path=path,segment=segment))
    return out


def example(t):
    """CON.txt and regular name."""
    d=empty(files={"CON.txt":{},"Contacts.txt":{}})
    t.assertEqual(evaluate(d),[dict(path="CON.txt",segment="CON.txt")])
