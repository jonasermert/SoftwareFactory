"""Local evaluations for explicit JSON inputs, shared by both dashboard transports."""
from functools import lru_cache, partial
from importlib import import_module
from importlib.util import find_spec
import json
from scripts.access import Denied
from ..common import card, choice, digest, now, report, require


@lru_cache(maxsize=1)
def blocks():
    result={}
    for start in range(221,501,10):
        path=f"{__name__}.b{start}"
        if find_spec(path):
            result[start]=import_module(path)
    return result


def sections():
    from .review import panel as review_panel
    return {"phase_review":("Evidence 208–500",review_panel),**{f"lab{n}":(f"{n}–{n+9} · {m.TITLE}",partial(panel,start=n))
            for n,m in blocks().items()}}


def checked(value,depth=0):
    require(depth<=16,"Too many nestings.")
    if isinstance(value,(dict,list)):
        require(len(value)<=512,"Maximal 512 Elements per collection.")
        for item in (value.values() if isinstance(value,dict) else value):
            checked(item,depth+1)
    if type(value) is float:
        from math import isfinite
        require(isfinite(value), "Finite number required.")
    if type(value) is int:
        require(abs(value)<=10**15)


def distinct_fields(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "Double JSON field.")
        result[key] = value
    return result


def evaluate(number,raw):
    require(type(number) is int and 221<=number<=500)
    module=blocks().get(221+10*((number-221)//10))
    require(module,"Module missing.")
    issue,title,run,example=module.TOOLS[number]
    try:
        require(isinstance(raw,str) and len(raw.encode())<=48000)
        args=json.loads(raw, object_pairs_hook=distinct_fields)
        checked(args)
        require(type(args) is dict and set(args)==set(json.loads(example)),"Compare input fields with the example.")
        fingerprint=digest(args)
        output=run(**args)
        encoded=json.dumps(output,ensure_ascii=False,allow_nan=False,sort_keys=True)
        require(len(encoded.encode())<=120000,"Result too big. Reduce the choice.")
        return dict(phase=number,issue=issue,title=title,inputHash=fingerprint,result=json.loads(encoded))
    except Denied:
        raise
    except (ValueError,TypeError,KeyError,IndexError,AttributeError,ArithmeticError,RecursionError,RuntimeError) as exc:
        raise Denied(400,"Check data format or values.") from exc


def panel(c,start):
    module=blocks()[start]
    if c.op:
        c.access()
        require(c.op in ("sample","evaluate","save") and c.ref in {str(n) for n in module.TOOLS})
    yield card(module.TITLE,"Local evaluation · Entries are not externally checked.",
               "Enter only cleaned data. Saved reports are visible in the project.")
    for number,(issue,title,run,example) in module.TOOLS.items():
        key=str(number)
        actions=[]
        if c.operator:
            actions=[choice("Example of how to","sample",key),
                     choice("Evaluating your own data","evaluate",key,**{"Enter JSON":example})]
        yield card(f"{number} · {title}",run.__doc__,"Example · "+example,actions=actions)
        if c.op and c.ref==key:
            raw=example if c.op=="sample" else c.fields["Enter JSON"]
            data=dict(evaluate(number,raw),project=c.key,example=c.op=="sample")
            token=digest(data)
            if c.op=="save":
                require(token==c.fields["token"],"Result changed.")
                history=c.get("lab",key,[])
                if not any(row["token"]==token for row in history):
                    history.insert(0,dict(data,token=token,actor=c.user["name"],at=now()))
                    c.save("lab",key,history[:10])
            else:
                buttons=[choice("Save in the project","save",key,{"Enter JSON":raw,"token":token})] if c.op=="evaluate" else []
                yield report("Example" if data["example"] else "Preview",data,
                             json.dumps(data["result"],ensure_ascii=False,indent=2)[:5000],actions=buttons)
        rows=c.get("lab",key,[])
        if rows:
            yield report("Saved results · "+key,rows,f"{len(rows)} Versions",
                         json.dumps(rows[0]["result"],ensure_ascii=False)[:700])

