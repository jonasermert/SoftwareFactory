"""Compare draft identifiers to visible profiles and literal native declarations."""
import re
from pathlib import Path
from scripts.projects import package_root
from scripts.access import Denied
from scripts.github_api import Problem
from .common import allowed,card,choice,digest,require,report
from .starter_options import current

NATIVE={
    "android":(("android/app/build.gradle","android/app/build.gradle.kts"),
               r"""(?m)^\s*applicationId\s*(?:=\s*)?["']([a-zA-Z0-9_.]+)["']"""),
    "ios":(("ios/Runner.xcodeproj/project.pbxproj",),
           r'(?m)^\s*PRODUCT_BUNDLE_IDENTIFIER\s*=\s*"?([a-zA-Z0-9.-]+)"?\s*;'),
}


def identifiers(plan):
    package=plan["package"]
    parts=package.split("_")
    result={"dart":package}
    if "android" in plan["platforms"]:
        result["android"]=plan["organization"]+"."+package
    if "ios" in plan["platforms"]:
        result["ios"]=plan["organization"]+"."+parts[0]+"".join(v.capitalize() for v in parts[1:])
    return result


def native(root,kind):
    paths,pattern=NATIVE[kind]
    values=set()
    for path in paths:
        file=root/path
        if file.resolve()!=file or file.is_symlink() or not file.is_file() or file.stat().st_size>1048576:
            continue
        values.update(re.findall(pattern,file.read_text(encoding="utf-8")))
    return values


def compare(wanted,profiles):
    collisions=[]
    unknown=[]
    for project,values in profiles:
        for kind,name in wanted.items():
            items=values.get(kind)
            if items is None:
                continue
            if not items:
                unknown.append(f"{project} · {kind}")
            elif name.casefold() in {v.casefold() for v in items}:
                collisions.append(f"{project} · {kind} · {name}")
    return dict(ids=wanted,collisions=collisions,unknown=unknown)


def collect(c,wanted):
    from scripts.work_orders import checkout
    links=c.store.overview.links.links()
    for key,profile in c.store.projects.items():
        if not allowed(c,key) or not profile["type"].startswith(("dart-","flutter-")):
            continue
        values={"dart":{profile["name"]}}
        if profile["type"]=="flutter-app":
            for kind in wanted.keys() & NATIVE.keys():
                values[kind]=set()
            try:
                if key in links and checkout(c.store.overview,key,profile):
                    folder=package_root(Path(links[key]).resolve(),profile)
                    for kind in wanted.keys() & NATIVE.keys():
                        values[kind]=native(folder,kind)
            except (Denied,Problem,ValueError,OSError,RuntimeError):
                pass
        yield key,values


def panel(c,ref,item):
    plan=current(c,ref)
    if not plan:
        return
    wanted=identifiers(plan)
    token=digest(plan)
    yield card("Proposed identifiers",*[f"{k} · {v}" for k,v in wanted.items()],
               actions=[choice("Checking visible projects","ids",ref,{"plan":token})])
    if c.op=="ids" and c.ref==ref:
        require(c.fields.get("plan")==token,"Draft modified.")
        result=compare(wanted,collect(c,wanted))
        yield report("Registry identifiers",result,
                     "Only visible projects and statically readable identifiers",
                     *["Conflict · "+x for x in result["collisions"]],
                     *["Open · "+x for x in result["unknown"]],
                     None if result["collisions"] else "No known collision")
