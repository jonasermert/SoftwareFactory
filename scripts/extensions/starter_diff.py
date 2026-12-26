"""Read-only comparison against the selected verified package."""
import hashlib
from pathlib import Path
from scripts.projects import package_root
from .common import card,choice,require,report,checkout,digest
from .starter_options import current
from .starters import regular


def render(value,plan):
    for key in ("package","organization","platforms","features"):
        replacement=plan[key]
        if isinstance(replacement,list):
            replacement=", ".join(replacement)
        value=value.replace("{{"+key+"}}",replacement)
    require("{{" not in value,"Unknown master placeholder.")
    return value.encode("utf-8")


def classify(root,name,content):
    path=root
    for part in Path(name).parts:
        if part in ("",".","..") or not regular(path) or not path.is_dir():
            return "locked"
        found=False
        for entry in path.iterdir():
            if entry.name.casefold()==part.casefold():
                if entry.name!=part:
                    return "Conflict"
                found=True
        if not found:
            return "new"
        path=path/part
        if not regular(path) or path.resolve()!=path:
            return "locked"
    if not path.is_file() or path.stat().st_nlink!=1:
        return "locked"
    if path.stat().st_size!=len(content):
        return "Conflict"
    with path.open("rb") as stream:
        return "identical" if stream.read(len(content)+1)==content else "Conflict"


def preview(root,item,plan):
    rows=[]
    for name,value in sorted(item["files"].items()):
        content=render(value,plan)
        try:
            state=classify(root,name,content)
        except (OSError,RuntimeError):
            state="locked"
        rows.append(dict(path=name,state=state,size=len(content),sha256=hashlib.sha256(content).hexdigest()))
    return rows


def panel(c,ref,item):
    plan=current(c,ref)
    if not plan:
        return
    yield card("File Preview · "+item["name"],"Comparison with the current checkout. No changes.",
               actions=[choice("Compare files","diff",ref,{"plan":digest(plan)})])
    if c.op!="diff" or c.ref!=ref:
        return
    require(c.fields.get("plan")==digest(plan),"Draft modified.")
    root,head=checkout(c)
    require(root,"Link a checkout first for file comparison.")
    target=package_root(root.resolve(),c.store.projects[c.key])
    rows=preview(target,item,plan)
    yield report("Scheduled files",dict(template=ref,project=c.key,head=head,plan=plan,files=rows),
                 head,*[f"{v['state']} · {v['path']} · {v['size']} Byte" for v in rows])
