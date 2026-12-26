"""Per-account plans bound to the exact template contents."""
import re
from .common import card,choice,digest,require,report

RESERVED=set("""abstract as assert async augment await base break case catch class const continue
covariant default deferred do dynamic else enum export extends extension external factory false
final finally for get hide if implements import in interface is late library mixin native new null
of on operator part required rethrow return sealed set show static super switch sync this throw
true try type typedef var void when while with yield dart flutter test pub""".split())


def selected(field,raw,allowed,optional=False):
    if optional and raw.strip()=="-":
        return []
    parts=[s.strip() for s in raw.split(",")]
    require(all(v in allowed for v in parts) and len(parts)==len(set(parts)),
            field+" · Select only offered values once.")
    return sorted(parts)


def validate(fields,item):
    require(set(fields)=={"Package","Organization","Platforms","Features"},"Check input fields.")
    package=fields["Package"].strip()
    require(len(package)<=60 and re.fullmatch(r"[a-z][a-z0-9]*(?:_[a-z0-9]+)*",package)
            and package not in RESERVED,"Package · Use lower case, numeric and underscore. Avoiding Reserved Names.")
    org=fields["Organization"].strip()
    require(len(org)<=120 and re.fullmatch(r"[a-z][a-z0-9]*(?:\.[a-z][a-z0-9]*)+",org),
            "Organization · For example, the example.")
    return dict(package=package,organization=org,
                platforms=selected("Platforms",fields["Platforms"],item["platforms"]),
                features=selected("Features",fields["Features"],item["features"],True))


def key(c,ref):
    return digest([c.user["name"],ref])


def current(c,ref):
    return c.get("starterDraft",key(c,ref)) if c.operator else None


def panel(c,ref,item):
    if not c.operator:
        return
    if c.op=="options" and c.ref==ref:
        c.save("starterDraft",key(c,ref),validate(c.fields,item))
    plan=current(c,ref)
    yield card("Project design · "+item["name"]+" "+item["version"],
        "Platforms · "+", ".join(item["platforms"]),
        "Features · "+(", ".join(item["features"]) or "None")+" · Minus sign for no selection",
        actions=[choice("Testing and storing design","options",ref,
            Package="my_app",Organization="de.beispiel",Platforms=", ".join(item["platforms"]),Features="-")])
    if plan:
        yield report(plan["package"],dict(plan,template=ref),plan["organization"],
                     ", ".join(plan["platforms"]),"Features · "+(", ".join(plan["features"]) or "None"))
