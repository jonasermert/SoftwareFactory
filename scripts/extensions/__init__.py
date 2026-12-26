"""Only packaged Factory extensions are registered, never checkout code."""
from functools import lru_cache, partial
from importlib import import_module
from importlib.util import find_spec
from scripts.ops_core import require

GROUPS = ["Tasks and dependencies","Maturity and throughput","CI demonstrations","Test and PR quality","Releases and change history","Time and cost","Testing machine and restart","Flutter project review","Portability of the Git tree","Integrity of the evidence"]


@lru_cache(maxsize=1)
def catalogue():
    result = {}
    for number in range(71, 201):
        path = f"{__name__}.p{number:03}"
        if find_spec(path):
            result[number] = import_module(path)
    return result


def display(c, module):
    if c.op:
        c.access()
    yield from module.panel(c)


def sections():
    entries = {}
    for number, module in catalogue().items():
        if number <= 100:
            entries[f"p{number}"] = (f"{number} · {module.TITLE}", partial(display, module=module))
        else:
            group = (number - 101) // 10
            from .reports import panel
            entries[f"reports{group}"] = (GROUPS[group], partial(panel, group=group))
    from .lab import live
    entries["merge_view"] = ("PR reconciliation",live.panel)
    entries["project_stats"] = ("Project portfolio",live.portfolio)
    from . import rehearsal_review
    entries["rehearsal"] = ("General sample",rehearsal_review.panel)
    return entries


def checks(db, doc):
    reasons = []
    for module in catalogue().values():
        if hasattr(module, "gate"):
            reasons.extend(module.gate(db, doc))
    return reasons
