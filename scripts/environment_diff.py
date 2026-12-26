import argparse
import json
from pathlib import Path
from scripts.ops_core import require,button,card
from scripts.runtime_profile import current,capture


def flatten(profile):
    fields={k:profile.get(k) for k in ("os","arch","schema")}
    for category in ("tools","locks"):
        fields.update({category+"."+k:v for k,v in profile.get(category,{}).items()})
    return fields


def compare(first,second):
    a,b=flatten(first),flatten(second)
    result=[]
    for field in sorted(set(a)|set(b)|{"tools.git","tools.python","tools.frameworkVersion","tools.dartSdkVersion"}):
        x,y=a.get(field),b.get(field)
        if not x and not y:
            status="Both sides unknown · No SDK detection"
        elif x!=y:
            status="Other environment · Re-examine steps"
        else:
            status="Equal"
        result.append(f"{field} · {x or 'missing'} → {y or 'missing'} · {status}")
    return result


def panel(c):
    require(c.op in ("","compare"))
    profiles={j["id"]:j["profile"] for j in c.all("run") if j.get("profile")}
    local=current(c)
    if local:
        profiles["Current"]=local
    if len(profiles)>1:
        yield card("Choose two profiles",actions=[button("Showing differences","compare",
                   fields={"Profile A":list(profiles),"Profile B":list(profiles)})])
    if c.op:
        a,b=c.fields["Profile A"],c.fields["Profile B"]
        require(a!=b)
        yield card(a+" → "+b,*compare(profiles[a],profiles[b]))
    for key,profile in profiles.items():
        yield card(key,profile["sha256"],*[f"{k} · {v}" for k,v in flatten(profile).items()],
                   export=json.dumps(profile,indent=2))
    if not profiles:
        yield card("No checkout or saved profiles")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("folder",type=Path)
    folder=parser.parse_args().folder.resolve()
    if not folder.is_dir():
        parser.error("Project folder missing")
    print(json.dumps(capture(folder),indent=2))
