"""Phase 179 · Determining missing version limits."""

from .reports import empty

TITLE = "Determining missing version limits"
GOAL = "List dependencies without borders or with any separate from SDK sources."


def evaluate(d):
    result=[]
    for section in ("dependencies","dev_dependencies"):
        for k,v in (d.spec.get(section) or {}).items():
            if isinstance(v,dict):
                if {"sdk","git","path"} & v.keys():
                    continue
                v=v.get("version")
            if v is None or str(v).strip() in ("","any"):
                result.append(dict(section=section,package=k))
    return result


def example(t):
    """SDK dependency without version string."""
    d=empty(spec={"name":"demo","flutter":{}},files={})
    d.spec["dependencies"]={"flutter":{"sdk":"flutter"},"a":"any","b":None}
    t.assertEqual([r["package"] for r in evaluate(d)],["a","b"])
