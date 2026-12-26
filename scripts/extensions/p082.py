"""Phase 82 · Compare public Dart APIs between two versions."""
import argparse
from pathlib import Path
import posixpath
import json
import re
from .common import checkout,tree,blob,choice,require,report,card
from scripts.stability import sha

TITLE = "Dart API comparison"


def symbols(files,entry,notes=None):
    """Conservative source scan. Ambiguous export paths are never followed."""
    notes=[] if notes is None else notes
    def visit(path,stack):
        if path in stack or path not in files:
            notes.append(f"{path} · Cycle or lack of export")
            return {}
        result={}
        owner=""
        depth=0
        buf=""
        source=re.sub(r"/\*.*?\*/",lambda m:"\n"*m[0].count("\n"),files[path],flags=re.S)
        for number,raw in enumerate(source.splitlines(),1):
            value=raw.split("//")[0].strip()
            if not value or value.startswith("@"):
                continue
            if depth>(1 if owner else 0):
                depth+=value.count("{")-value.count("}")
                if depth<=0:
                    owner=""
                continue
            if value.startswith("}"):
                depth=max(0,depth-1)
                if not depth:
                    owner=""
                continue
            if not buf:
                line=number
            buf=(buf+" "+value).strip()
            if buf.count("(")>buf.count(")") or not any(c in buf for c in (";","{","=>")):
                continue
            value,buf=buf,""
            export=re.fullmatch(r"""(?:export|part)\s+['"]([^'"]+)['"](?:\s+(show|hide)\s+([\w,\s]+))?;""",value)
            if export and ":" not in export[1]:
                sub=posixpath.normpath(posixpath.join(posixpath.dirname(path),export[1]))
                names=set(re.findall(r"\w+",export[3] or ""))
                for key,row in visit(sub,stack|{path}).items():
                    if export[2] and ((key.split(".")[0] in names)!=(export[2]=="show")):
                        continue
                    if key in result and result[key]!=row:
                        notes.append(key+" · Ambiguous export")
                    result[key]=row
                continue
            if value.startswith(("export ","part ","import ","library ")):
                if value.startswith("export "):
                    notes.append(f"{path}:{line} · Checking export manually")
                continue
            depth=max(0,depth+value.count("{")-value.count("}"))
            decl=re.match(r"(?:(?:abstract|final|base|sealed|interface) )*(?:class|enum|mixin|typedef|extension) (\w+)",value)
            method=re.match(r"(?:[\w<>,? ]+ )?(\w+(?:\.\w+)?)(?:<[^>]+>)?\s*\(",value)
            if decl:
                owner=decl[1] if depth else ""
                key=decl[1]
                signature=value.split("{")[0]
                if "{" in value and value.split("{",1)[1].strip(" }"):
                    notes.append(f"{path}:{line} · Checking inline declarations")
            elif method:
                key=method[1]
                if "._" in key or key.startswith("_") or owner.startswith("_"):
                    continue
                if owner:
                    key=owner+"."+key
                signature=re.split(r"\)\s*(?:async\s*)?\{",value.split("=>")[0])[0]
                if signature.count("(")>signature.count(")"):
                    signature+=")"
            else:
                if not owner.startswith("_"):
                    notes.append(f"{path}:{line} · Check declaration")
                continue
            if not key.startswith("_"):
                result[key]=dict(path=path,line=line,signature=re.sub(r"\s+"," ",signature.rstrip("; {")))
        return result
    return visit(entry,set())


def compare(a,b):
    return [dict(symbol=k,status="Complemented" if k not in a else "Removed" if k not in b else
                 "Check for signature",base=a.get(k),head=b.get(k)) for k in sorted(set(a)|set(b))
            if a.get(k,{}).get("signature")!=b.get(k,{}).get("signature")]


def inventory(root,ref,entry,notes=None):
    index=tree(root,sha(ref))
    require(entry in index and entry.startswith("lib/") and not entry.startswith("lib/src/"))
    files={p:blob(root,index,p) for p in index if p.startswith("lib/") and p.endswith(".dart")}
    return symbols(files,entry,notes)


def panel(c):
    root,head=checkout(c)
    if not root:
        yield card("Checkout missing")
        return
    yield card("API statement · v2","Source text analysis. Manually check complex exports and overloads.",
        actions=[choice("Compare API","compare",Baseline="Commit",Library="lib/package.dart")] if c.operator else [])
    if c.op=="compare":
        a=sha(c.fields["Baseline"])
        entry=c.fields["Library"]
        notes=[]
        before,after=(inventory(root,r,entry,notes) for r in (a,head))
        changes=compare(before,after)
        c.save("api",head,dict(schema=2,base=a,head=head,entry=entry,before=before,after=after,notes=notes,changes=changes))
    data=c.get("api",head)
    if data:
        yield report("Check version selection manually",data,*data.get("notes",[]))
        for change in data["changes"]:
            for side in ("base","head"):
                v=change[side]
                if v and re.fullmatch(r"[\w./-]+",v["path"]):
                    yield card(change["status"]+" · "+side,v["signature"],url="https://github.com/"+c.store.projects[c.key]["repository"]+
                               f"/blob/{data[side]}/{v['path']}#L{v['line']}-L{v['line']}")


def example(t):
    files={"lib/a.dart":"export 'src/b.dart';","lib/src/b.dart":"int x(int n) => n;\nint _secret() => 3;"}
    lib={"lib/a.dart":"export 'src/b.dart' show Client;", "lib/src/b.dart":"class Client {\n Client.named(\n String key,\n );\n Future<int> read(\n {required int n}\n ) async {\n return 1;\n }\n}\nint other() => 3;"}
    t.assertEqual(set(symbols(lib,"lib/a.dart")),{"Client","Client.Client.named","Client.read"})
    a=symbols(files,"lib/a.dart")
    t.assertEqual(list(a),["x"])
    t.assertEqual(compare(a,{})[0]["status"],"Removed")
    t.assertEqual(compare(a,symbols({"lib/a.dart":"int x(String n) => 0;"},"lib/a.dart"))[0]["status"],"Check for signature")


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("root",type=Path)
    p.add_argument("entry")
    p.add_argument("refs",nargs=2)
    args=p.parse_args()
    notes=[]
    before,after=(inventory(args.root,r,args.entry,notes) for r in args.refs)
    diff=compare(before,after)
    print(json.dumps(dict(schema=2,base=args.refs[0],head=args.refs[1],before=before,after=after,notes=notes,
                          changes=diff,version="Checking Major" if any(r["base"] for r in diff) else "Checking minor" if diff else "Test manually")))
