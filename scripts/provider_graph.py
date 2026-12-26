"""Inspect simple Riverpod declarations, without running a project."""
import re

SKIP=re.compile(r"""//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'""",re.S)
DECL=re.compile(r"\b(?:final|var)\s+([A-Za-z_]\w*)\s*=\s*(?:\w*Provider)\b")
CONTROL=re.compile(r"\b(\w+)\s*=\s*(StreamController|TextEditingController|AnimationController)\b")
WATCH=re.compile(r"\bref\s*\.\s*(watch|read|listen)\s*\(\s*(\w+)")


def inspect(source):
    graph=[]
    leaks=[]
    for path,text in sorted(source["files"].items()):
        if not path.endswith(".dart"):
            continue
        clean=SKIP.sub(lambda m:re.sub("[^\n]"," ",m[0]),text)
        declarations=list(DECL.finditer(clean))
        for i,match in enumerate(declarations):
            end=declarations[i+1].start() if i+1<len(declarations) else len(clean)
            segment=clean[match.start():end]
            level=0
            started=False
            for pos,c in enumerate(segment):
                if c=="(":
                    started=True
                    level+=1
                elif c==")":
                    level-=1
                if started and level==0:
                    segment=segment[:pos+1]
                    break
            def line(offset):
                return clean.count("\n",0,match.start()+offset)+1
            deps=[dict(kind=m[1],target=m[2],line=line(m.start())) for m in WATCH.finditer(segment)]
            graph.append(dict(file=path,provider=match[1],line=line(0),edges=deps))
            for obj in CONTROL.finditer(segment):
                method="close" if obj[2]=="StreamController" else "dispose"
                action=re.escape(obj[1])+r"\s*\.\s*"+method
                callback=r"ref\s*\.\s*onDispose\s*\(\s*(?:"+action+r"|\(\s*\)\s*=>\s*"+action+r"\s*\(\s*\))\s*\)"
                if not re.search(callback,segment[obj.end():]):
                    leaks.append(dict(file=path,line=line(obj.start()),name=obj[1],provider=match[1]))
    found={(x["file"],x["line"]) for x in leaks}
    analyzer={(x["file"],x["line"]) for x in source.get("analyzer",[])}
    return dict(graph=graph,leaks=leaks,onlySource=sorted(found-analyzer),
                onlyAnalyzer=sorted(analyzer-found),both=sorted(found&analyzer))
