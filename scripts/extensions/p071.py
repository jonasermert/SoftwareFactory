"""Phase 71 · Project knowledge as a versioned list of sources tied to orders."""
from pathlib import Path
import argparse
import hashlib
import json
import re
from scripts.access import Denied
from scripts.github_api import Problem
from scripts.desktop_checkouts import git
from .common import blob,tree,require,checkout,orders,choice,report,card,version,digest

TITLE = "Source list"


def extract(root,head,path,start,end):
    require(re.fullmatch(r"(?:README\.md|docs/[a-zA-Z0-9_./-]+\.(?:md|txt))",path) and ".." not in path)
    require(1<=start<=end<start+80)
    lines=blob(root,tree(root,head),path).splitlines()
    require(end<=len(lines))
    text="\n".join(lines[start-1:end])
    require(len(text.encode())<=8192 and text.strip())
    return dict(path=path,start=start,end=end,size=len(text.encode()),sha256=hashlib.sha256(text.encode()).hexdigest()),text


def validate(root,head,data):
    require(data["commit"]==head and data["schema"]=="factory.sources.v1")
    return [extract(root,head,v["path"],v["start"],v["end"])[0] for v in data["sources"]]==data["sources"]


def panel(c):
    root,head=checkout(c)
    shared=c.key in c.store.shared
    docs=orders(c)
    if c.op:
        require(shared and root and c.op in ("preview","bind"))
        doc=next((v for v in docs if v["sha256"]==c.ref),None)
        require(doc and head==doc["commit"],"Order or commit obsolete.")
        raw=json.loads(c.fields["Sources JSON"])
        require(isinstance(raw,list) and 1<=len(raw)<=10)
        values=[extract(root,head,v["path"],int(v["start"]),int(v["end"])) for v in raw]
        data=dict(schema="factory.sources.v1",project=c.key,commit=head,order=c.ref,task=doc["taskId"],
                  version=doc["version"],sources=[v[0] for v in values])
        if c.op=="bind":
            require(c.fields["preview"]==digest(data))
            version(c,"sources",data)
        else:
            yield card("Preview",*[f"{v['path']} · {v['start']}–{v['end']}\n{text}" for v,text in values],
                       actions=[choice("Binding of choices","bind",c.ref,dict(c.fields,preview=digest(data)))])
    if not shared:
        yield card("Project knowledge not released","FACTORY_KNOWLEDGE check. Content remains hidden.")
    for d in docs:
        actions=[]
        if shared and root and head==d["commit"] and c.operator:
            actions=[choice("Preview","preview",d["sha256"],**{"Sources JSON":'[{"path":"README.md","start":1,"end":3}]'})]
        yield card(f"Order #{d['taskId']} · v{d['version']}",d["commit"],actions=actions)
    for data in c.all("sources"):
        title=f"#{data['task']} v{data['version']} · {digest(data)[:12]}"
        if not shared:
            yield card(title,"Access to the EU")
            continue
        active=any(d["sha256"]==data["order"] for d in docs)
        try:
            active=active and root and validate(root,head,data)
        except (Denied,Problem):
            active=False
        yield report(title,data,"Current" if active else "Stale",data["commit"],
                     *[f"{v['path']} · {v['start']}–{v['end']} · {v['sha256']}" for v in data["sources"]])


def example(t):
    from tempfile import TemporaryDirectory
    import subprocess
    with TemporaryDirectory() as folder:
        root=Path(folder)
        def run(*args):
            return subprocess.check_output(["git","-c","user.name=Test","-c","user.email=test@example.org",*args],cwd=root).decode().strip()
        run("init","-q")
        file=root/"README.md"
        file.write_text("one\ntwo")
        run("add",".")
        run("commit","-qm","one")
        head=run("rev-parse","HEAD")
        item,text=extract(root,head,"README.md",2,2)
        t.assertEqual(text,"two")
        file.write_text("new\none\ntwo")
        run("commit","-qam","two")
        t.assertNotEqual(item,extract(root,run("rev-parse","HEAD"),"README.md",2,2)[0])
        with t.assertRaises(Denied):
            extract(root,head,"../README.md",1,1)


if __name__=="__main__":
    from scripts.projects import project,verify_origin
    parser=argparse.ArgumentParser()
    parser.add_argument("file",type=Path)
    parser.add_argument("root",type=Path)
    args=parser.parse_args()
    data=json.loads(args.file.read_text())
    verify_origin(args.root,project(data["project"])["repository"])
    raise SystemExit(0 if validate(args.root,git(args.root,"rev-parse","HEAD"),data) else 2)
