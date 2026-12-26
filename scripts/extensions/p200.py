"""Phase 200 · Bundling project-wide integrity report."""
from scripts.work_orders import digest
from .reports import empty

TITLE = "Bundling project-wide integrity report"
GOAL = "findings from 191–199 Bring together the rule number, affected identifiers and checksum."


def bundle(d,rules):
    missing=[]
    findings={}
    for n in range(191,200):
        if n not in rules:
            missing.append(n)
            continue
        try:
            findings[str(n)]=rules[n].evaluate(d)
        except (ValueError,KeyError,TypeError,AttributeError):
            missing.append(n)
    data=dict(project=d.project,missing=missing,findings=findings)
    return [dict(data,sha256=digest(data))]


def evaluate(d):
    from . import catalogue
    return bundle(d,catalogue())


def example(t):
    """Explicitly leave open incomplete rule set."""
    d=empty()
    t.assertEqual(bundle(d,{})[0]["missing"],list(range(191,200)))
