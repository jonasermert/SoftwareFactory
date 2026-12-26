"""Read immutable Git blobs, never execute a checkout from the dashboard."""
import json
import posixpath
import re
from collections import defaultdict

from ..common import blob, card, checkout, choice, digest, manifest, report, require, tree
from ...desktop_checkouts import git
from . import b221, b231, b241, b261, b291, b301, b331, b381, b391


def scan(root, head, package):
    index = tree(root, head)
    require(package in index and posixpath.basename(package) == "pubspec.yaml",
            "Path of the pubspec.yaml Specify in the commit.")
    prefix = package[:-len("pubspec.yaml")]
    spec = manifest(root, index, package)
    name = spec["name"]
    require(isinstance(name, str) and re.fullmatch("[a-z][a-z0-9_]*", name))
    selected = {}
    ignored = []
    total = 0
    for path, meta in sorted(index.items()):
        if not path.startswith(prefix):
            continue
        rel = path[len(prefix):]
        if not (rel.startswith(("lib/", "test/", "integration_test/")) and rel.endswith((".dart", ".arb"))
                or rel in ("android/app/src/main/AndroidManifest.xml", "openapi.json", "pubspec.lock")):
            continue
        if meta["mode"] not in ("100644", "100755") or meta["size"] > 262144:
            ignored.append(rel)
            continue
        total += meta["size"]
        require(len(selected) < 200 and total <= 4_000_000, "Package too big. Selecting a smaller part package.")
        selected[rel] = blob(root, index, path)
    dart = {k:v for k,v in selected.items() if k.endswith(".dart")}
    require(dart, "No dart sources found.")
    edges = b221.imports({name:"lib"}, dart)
    require(len(edges) <= 1500)
    graph = defaultdict(list)
    for edge in edges:
        if edge["resolved"]:
            graph[edge["source"]].append(edge["target"])
    tests = sorted(p for p in dart if p.endswith("_test.dart"))
    parents = git(root, "rev-list", "--parents", "-n", "1", head).split()[1:]
    changed = sorted(selected)
    if parents:
        delta = git(root, "diff", "--no-ext-diff", "--no-textconv", "--no-renames",
                    "--name-only", "-z", parents[0], head)
        changed = sorted(p[len(prefix):] for p in delta.split("\0") if p and p.startswith(prefix))
    impacted = b301.affected(changed, graph, tests)
    broad = bool(ignored or not impacted or any(p not in dart for p in changed))
    paths = []
    locations = []
    labels = []
    channels = []
    for path, src in dart.items():
        for n, line in enumerate(src.splitlines(), 1):
            match = re.search(r"""\bpath:\s*['"](/[^'"]{0,180})['"]""", line)
            if match:
                paths.append(match[1])
                locations.append([path,n,match[1]])
            if "IconButton(" in line and "tooltip:" not in line and "semanticLabel:" not in line:
                labels.append([path,n])
            match = re.search(r"""\b(Method|Event|BasicMessage)Channel\(\s*['"]([^'"]+)['"]""", line)
            if match:
                channels.append([path,n,match[1],match[2]])
    require(len(paths) <= 128)
    arb = {p:json.loads(v) for p,v in selected.items() if p.endswith(".arb")}
    translations = {}
    for p, obj in arb.items():
        base = posixpath.join(posixpath.dirname(p),"app_en.arb")
        if base not in arb:
            translations[p] = {"missingTemplate":base}
        elif p != base:
            translations[p] = dict(b261.missing(arb[base],obj,{}),
                                   parameters=b261.placeholders(arb[base],obj), plural=b261.plurals(obj))
    android = "android/app/src/main/AndroidManifest.xml"
    permissions = None
    if android in selected:
        previous = tree(root,parents[0]) if parents else {}
        old = blob(root,previous,prefix+android) if prefix+android in previous else "<manifest/>"
        permissions = b331.manifest(old,selected[android])
    deps = {}
    for key in ("dependencies","dev_dependencies","dependency_overrides"):
        deps[key] = {k:v if isinstance(v,str) and re.fullmatch(r"[0-9.^<>= *+-]+",v)
                     else "custom" for k,v in (spec.get(key) or {}).items()}
    versions = {}
    if "pubspec.lock" in selected:
        lock = manifest(root, index, prefix+"pubspec.lock")
        versions = {k:v["version"] for k,v in lock["packages"].items() if isinstance(v.get("version"),str)}
    output = dict(locked=b391.components(versions,{}), commit=head, package=package, name=name, skipped=ignored,
                  files=len(selected), bytes=total, changed=changed,
                  imports=edges, unresolved=[e["target"] for e in edges if not e["resolved"]
                                             and not e["target"].startswith("external/")],
                  cycles=b221.cycles([[e["source"],e["target"],e["references"][0]["line"]]
                                      for e in edges if e["resolved"]]),
                  routes=locations, collisions=b231.ambiguity(paths), channels=channels,
                  colors=b241.hardcoded(dart,[]), checkLabels=labels,
                  literals=[[p,n] for p,s in dart.items() for n,_ in b261.literal(s)],
                  translations=translations, androidAdded=permissions, dependencies=deps,
                  api=b291.openapi(json.loads(selected["openapi.json"])) if "openapi.json" in selected else None,
                  tests=tests, affected=impacted, suggested=tests if broad else impacted,
                  publicDocs={p:b381.docs(s) for p,s in dart.items() if p.startswith("lib/")},
                  exportWarnings=b391.exclude([p for p in index if p.startswith(prefix)]))
    require(len(json.dumps(output).encode()) <= 300000, "Too many findings.")
    return output


def panel(c):
    yield card("Testing the Flutter project", "Read the last commit of the linked checkout.",
               "Static notes on imports, tests, platforms, text and dependencies.",
               "Routes and semantics are line-based clues. ARB comparison with app_en.arb.",
               actions=[choice("Checking the roots of the project","scan",fixed={"Package":"pubspec.yaml"}),
                        choice("Checking the subpacket","scan",**{"Package":"apps/demo/pubspec.yaml"})] if c.operator else [])
    if c.op:
        c.access()
        require(c.op == "scan")
        root, head = checkout(c)
        require(root and head, "Linking checkout.")
        data = scan(root,head,c.fields["Package"])
        yield report(data["name"]+" · "+head[:10],data,
                     f"{data['files']} Files · {len(data['skipped'])} Skipped",
                     f"{len(data['cycles'])} Cycles · {len(data['unresolved'])} Unresolved internal references",
                     f"{len(data['suggested'])} Test recommendations · {len(data['checkLabels'])} Check labels",
                     "SHA-256 · "+digest(data))
