"""Phase 81 · Map dependencies between your own apps and packages."""
from collections import defaultdict
from .common import checkout,tree,manifest,allowed,card,report,require
from scripts.ops_core import Records
from scripts.access import Denied
from scripts.github_api import Problem
from scripts.work_orders import digest


TITLE = "Package relations"


def dependencies(spec,lock):
    direct={**spec.get("dependencies",{}),**spec.get("dev_dependencies",{})}
    overrides=spec.get("dependency_overrides",{})
    packages=lock.get("packages",{})
    for k in sorted(set(direct)|set(overrides)|set(packages)):
        value=overrides.get(k,direct.get(k))
        source=packages.get(k,{}).get("source","hosted")
        if isinstance(value,dict):
            source=next((x for x in ("git","path","sdk","hosted") if x in value),source)
        if source not in ("path","sdk","git","hosted"):
            source="unknown"
        yield dict(package=k,source=source,override=k in overrides,direct=k in direct)


def catalog(c):
    result={}
    for key in c.store.overview.links.links():
        if not allowed(c,key):
            continue
        view=Records(c.db,key)
        view.store=c.store
        root,head=checkout(view)
        if not root:
            continue
        try:
            index=tree(root,head)
            prefix=c.store.projects[key].get("directory",".").strip("./")
            prefix=prefix+"/" if prefix else ""
            spec=manifest(root,index,prefix+"pubspec.yaml")
            path=prefix+"pubspec.lock"
            lock=manifest(root,index,path) if path in index else {}
            result[key]=dict(name=spec["name"],commit=head,locked=bool(lock),edges=list(dependencies(spec,lock)))
        except (Problem,Denied,ValueError,TypeError,KeyError):
            continue
    return result


def links(data):
    names=defaultdict(list)
    for k,v in data.items():
        names[v["name"]].append(k)
    for key,v in data.items():
        for edge in v["edges"]:
            targets=names[edge["package"]]
            yield dict(edge,consumer=key,provider=targets[0] if len(targets)==1 else None,
                       conflict=len(targets)>1)


def panel(c):
    require(not c.op)
    data=catalog(c)
    edges=list(links(data))
    yield report("Package overview",dict(projects=data,edges=edges),
                 *[e["consumer"]+" → "+e["provider"] for e in edges if e["provider"]])
    for key,row in data.items():
        yield card(key,row["commit"],"Lock file available" if row["locked"] else "Lock file missing",
            "Used by · "+", ".join(e["consumer"] for e in edges if e["provider"]==key),
            *[f"{e['package']} · {e['source']} · "+("direct" if e["direct"] else "transitive")+
              (" · Override" if e["override"] else "")+(" · Conflict of names" if e["conflict"] else
              "" if e["provider"] else " · External or unexplained") for e in edges if e["consumer"]==key])


def example(t):
    edges=list(dependencies({"dependencies":{"lib":{"path":"/private"}}},{"packages":{"dep":{}}}))
    t.assertNotIn("/private",str(edges))
    d=dict(a=dict(name="a",edges=edges),b=dict(name="b",edges=edges),lib=dict(name="lib",edges=[]))
    t.assertEqual(sum(r["provider"]=="lib" for r in links(d)),2)
    d["other"]=d["lib"]
    t.assertTrue(any(r["conflict"] for r in links(d)))


if __name__=="__main__":
    import argparse,json
    from pathlib import Path
    p=argparse.ArgumentParser()
    p.add_argument("export",type=Path)
    p.add_argument("--project",action="append",required=True)
    a=p.parse_args()
    data={k:v for k,v in json.loads(a.export.read_text())["projects"].items() if k in a.project}
    print(json.dumps(dict(projects=data,edges=list(links(data))),indent=2))
