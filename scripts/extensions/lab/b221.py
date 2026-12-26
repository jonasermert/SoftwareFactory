"""Architecture and Features · 221–230."""
import posixpath
import re
from collections import deque

TITLE = "Architecture and Features"


def layers(allowed, imports):
    """Save rules for allowed dependencies between presentation, logic and data access per project."""
    return dict(rules=allowed,forbidden=[[a,b] for a,b in imports if a in allowed and b not in allowed[a]])


def imports(packages, files):
    """Resolve internal imports, exports and part files via the local package configuration."""
    edges={}
    for path,source in files.items():
        for line,raw in enumerate(source.splitlines(),1):
            m=re.match(r"""^\s*(import|export|part)\s+["']([^"']+)""",raw)
            if not m or m[2].startswith("dart:"):
                continue
            uri=m[2]
            if uri.startswith("package:"):
                package,_,relative=uri[8:].partition("/")
                target=posixpath.join(packages.get(package,"external/"+package),relative)
            else:
                target=posixpath.join(posixpath.dirname(path),uri)
            target=posixpath.normpath(target)
            edges.setdefault((path,target),[]).append(dict(kind=m[1],line=line))
    return [dict(source=a,target=b,references=v,resolved=b in files) for (a,b),v in sorted(edges.items())]


def cycles(edges):
    """Per import cycle, the shortest traceable path with source locations."""
    graph={}
    for a,b,line in edges:
        graph.setdefault(a,[]).append((b,line))
    found={}
    for root in graph:
        queue=deque([(root,[])])
        seen={root}
        while queue:
            node,path=queue.popleft()
            for target,line in graph.get(node,[]):
                route=path+[[node,target,line]]
                if target==root:
                    found.setdefault(tuple(sorted(x[0] for x in route)),route)
                elif target not in seen:
                    seen.add(target)
                    queue.append((target,route))
    return list(found.values())


def boundaries(edges):
    """Report direct access to private implementation folders outside of your own feature."""
    return  [p for owner,p in edges if p.split("/")[0]!=owner and "/src/" in p]


def pure(files, plugins):
    """Localize Flutter and plugin types in modules declared as pure Dart."""
    return [dict(path=p,line=i) for p,s in files.items() for i,l in enumerate(s.splitlines(),1)
            if re.search(r"\b(BuildContext|Widget|StatefulWidget|StatelessWidget)\b",l)
            or any("package:"+k+"/" in l for k in ["flutter",*plugins])]


def contract(feature):
    """Suggest a contract template with fake, adapter and contract tests via CLI."""
    if not re.fullmatch("[a-z][a-z0-9_]{0,40}",feature):
        raise ValueError()
    name=feature.title().replace("_","")
    return dict(preview=f"cli generate feature {feature} --dry-run",
                interface=f"abstract interface class {name}Repository {{ Future<List<String>> load(); }}",
                fake=f"class Fake implements {name}Repository {{ @override Future<List<String>> load() async => []; }}",
                adapter=f"class Adapter implements {name}Repository {{ Adapter(this.read); final Future<List<String>> Function() read; @override Future<List<String>> load() => read(); }}",
                contract="for (final repo in [Fake(), Adapter(() async => <String>[])]) { test(repo.runtimeType.toString(), () async => expect(await repo.load(), isEmpty)); }")


def async_state(events):
    """Create a configurable state model with transitions for load, content, empty state and errors."""
    current=None
    state="idle"
    ignored=[]
    for event,ref in events:
        if event=="start":
            current,state=ref,"loading"
        elif ref!=current or state!="loading":
            ignored.append(ref)
        elif event in ("content","empty","error"):
            state=event
        else:
            raise ValueError()
    return dict(state=state,ignored=ignored,dart="enum LoadState { idle, loading, content, empty, error }")


def disposal(source):
    """Report unclosed streams and controllers in supported Riverpod patterns with source locations."""
    if isinstance(source,dict):
        from scripts.provider_graph import inspect
        return inspect(source)
    source = re.sub(r"//[^\n]*|/\*.*?\*/", "", source, flags=re.S)
    controllers = re.findall(r"\b(\w+)\s*=\s*(?:Stream|TextEditing|Animation)Controller\b", source)
    disposed = re.findall(
        r"\bref\s*\.\s*onDispose\s*\(\s*(\(\s*\)\s*=>\s*)?"
        r"(\w+)\s*\.\s*(?:close|dispose)\s*(?(1)\(\s*\))\s*\)", source)
    closed = {v for _, v in disposed}
    return [name for name in controllers if name not in closed]


def decision(choice, reason, alternatives, replaceWhen, paths, files):
    """Version decisions with alternatives, affected paths, justification and repayment criteria."""
    return dict(choice=choice,reason=reason,alternatives=alternatives,replaceWhen=replaceWhen,paths=paths,stale=sorted(set(paths)-set(files)))


def regression(base, head):
    """Only newly incurred boundary violations to the base highlight as findings and show inventory load separately."""
    return dict(new=sorted(set(head)-set(base)),existing=sorted(set(head)&set(base)),fixed=sorted(set(base)-set(head)))


TOOLS = {
    221: (425, "Set package limits for features", layers, "{\"allowed\":{\"ui\":[\"domain\"],\"domain\":[]},\"imports\":[[\"ui\",\"domain\"],[\"domain\",\"data\"]]}"),
    222: (426, "Derive Dart Import Graph from the Analyzer", imports, "{\"packages\":{\"app\":\"lib\"},\"files\":{\"lib/a.dart\":\"import 'package:app/b.dart';\\nexport 'b.dart';\",\"lib/b.dart\":\"part 'c.dart';\"}}"),
    223: (427, "Help resolve cycles between features", cycles, "{\"edges\":[[\"a\",\"b\",1],[\"b\",\"a\",2],[\"b\",\"c\",3],[\"c\",\"b\",4]]}"),
    224: (428, "Check public feature interfaces", boundaries, "{\"edges\":[[\"login\",\"notes/src/store.dart\"],[\"login\",\"notes/notes.dart\"]]}"),
    225: (429, "Separating domain logic from Flutter dependencies", pure, "{\"files\":{\"domain/cart.dart\":\"void add(BuildContext context) {}\"},\"plugins\":[\"camera\"]}"),
    226: (430, "Creating data sources behind contracts", contract, "{\"feature\":\"notes\"}"),
    227: (431, "Create state models for asynchronous features", async_state, "{\"events\":[[\"start\",1],[\"start\",2],[\"content\",2],[\"error\",1]]}"),
    228: (432, "Examining provider life cycles", disposal, "{\"source\":\"final a = StreamController();\\nfinal b = TextEditingController();\\nref.onDispose(a.close);\"}"),
    229: (433, "Deposit architectural decisions on the code", decision, "{\"choice\":\"Repository\",\"reason\":\"offline\",\"alternatives\":[\"direct\"],\"replaceWhen\":\"API v2\",\"paths\":[\"old.dart\"],\"files\":[\"new.dart\"]}"),
    230: (434, "Checking architectural rules on pull request", regression, "{\"base\":[\"legacy\"],\"head\":[\"legacy\",\"new\"]}"),
}
