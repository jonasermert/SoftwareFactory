"""Phase 76 · Manage Flutter test equipment and simulators project-related."""
import hashlib
import hmac
import json
import re
import secrets
from .common import card,choice,require,now

TITLE = "Test equipment"
KINDS=("Android","Android-Emulator","iOS","iOS-Simulator")


def screen_name(value):
    # Profiles saved before the English migration use localized size names.
    if isinstance(value, str):
        return {"kompakt": "compact", "mittel": "medium", "breit": "wide"}.get(value, value)
    return value


def ready(device,node,stamp):
    return bool(not device.get("recheck") and node and node["state"]=="active" and node["verified"] and 0<=stamp-node["seen"]<300
                and 0<=stamp-device.get("observed",0)<300 and device["online"] and device["authorized"] and
                (not device["kind"].startswith("iOS") or node["os"]=="Darwin"))


def panel(c):
    machines={v["id"]:v for v in c.all("machine") if v["state"]!="removed"}
    if c.admin and machines:
        yield card("Device profile","Use only a local alias ID. No serial number or device name.",
            actions=[choice("Take over the status of the device","import",Machine=list(machines),
                **{"Profile JSON":'{"alias":"a1","kind":"Android","system":"15","screen":"compact","tests":["integration"],"online":true,"authorized":true}'})])
    if c.op=="import":
        c.access(admin=True)
        host=c.fields["Machine"]
        item=json.loads(c.fields["Profile JSON"])
        item["screen"] = screen_name(item["screen"])
        require(host in machines and item["kind"] in KINDS and item["screen"] in ("compact","medium","wide"))
        require(re.fullmatch(r"[0-9.]{1,14}",item["system"]) and set(item["tests"])<={"integration","golden","performance","accessibility"})
        require(type(item["online"]) is bool and type(item["authorized"]) is bool)
        salt=c.get("deviceSalt","private") or secrets.token_hex(32)
        c.save("deviceSalt","private",salt)
        ident=hmac.new(salt.encode(),(host+":"+item["alias"]).encode(),hashlib.sha256).hexdigest()[:16]
        old=c.get("device",ident,{})
        observed=item.get("observed",now())
        require(type(observed) is int and 0<=now()-observed<300)
        c.save("device",ident,dict({k:item[k] for k in ("kind","screen","system","tests","online","authorized")},
                                   id=ident,observed=observed,node=host,owner=old.get("owner"),
                                   recheck=old.get("recheck",False) or not item["authorized"] or not item["online"]))
    if c.op=="clean":
        c.access(admin=True)
        device=c.get("device",c.ref)
        require(device and device.get("recheck") and not device.get("owner") and
                c.fields.get("Confirmation")=="CLEANED" and ready(dict(device,recheck=False),machines.get(device["node"]),now()))
        device.update(recheck=False,checkedAt=now())
        c.save("device",c.ref,device)
    for item in c.all("device"):
        k=item["id"]
        ok=ready(item,machines.get(item["node"]),now())
        if c.ref==k and c.op in ("reserve","free"):
            if c.op=="reserve":
                require(ok and not item["owner"])
                item["owner"]=c.user["name"]
            else:
                require(c.admin or item["owner"]==c.user["name"])
                item["owner"]=None
            c.save("device",k,item)
        actions=[]
        if c.operator and ok and not item["owner"]:
            actions=[choice("Reserves","reserve",k)]
        elif item["owner"] and (c.admin or item["owner"]==c.user["name"]):
            actions=[choice("Approve","free",k)]
        if c.admin and item.get("recheck") and not item.get("owner"):
            actions.append(choice("Confirming clean-up","clean",k,Confirmation="CLEANED"))
        yield card(k+" · "+item["kind"],item["system"],screen_name(item["screen"]),item["node"],", ".join(item["tests"]),
                   "Check for clean-up" if item.get("recheck") else "Renew the status of the device" if now()-item.get("observed",0)>=300 else "Locked" if not ok else ("Reserved" if item["owner"] else "Available"),actions=actions)
    if not c.all("device"):
        yield card("Equipment proof missing","iOS Requires a confirmed macOS-Machine.")


def example(t):
    n=dict(os="Linux",verified=True,state="active",seen=100)
    d=dict(kind="Android",online=True,authorized=True,observed=100)
    t.assertFalse(ready(d,dict(n,seen=401),401))
    row=dict(id="private-id",name="private-name",targetPlatform="android-arm64",sdk="Android 15 (API 35)",emulator=False,isSupported=True)
    safe=profile(row,"compact",b"key",True)
    t.assertNotIn("private",str(safe))
    t.assertEqual(safe["kind"],"Android")
    t.assertEqual(profile(dict(row,emulator=True),"medium",b"key",False)["kind"],"Android-Emulator")
    t.assertTrue(ready(d,n,110))
    t.assertFalse(ready(dict(d,authorized=False),n,110))
    t.assertFalse(ready(dict(d,kind="iOS"),n,110))
    t.assertTrue(ready(dict(d,kind="iOS-Simulator"),dict(n,os="Darwin"),110))

def profile(row,screen,key,authorized):
    screen=screen_name(screen)
    platform=row["targetPlatform"].split("-")[0]
    require(platform in ("android","ios") and screen in ("compact","medium","wide"))
    version=re.search(r"\d+(?:\.\d+)*",row["sdk"])
    require(version and row["id"])
    virtual=row.get("emulator") is True
    kind=("Android-Emulator" if virtual else "Android") if platform=="android" else ("iOS-Simulator" if virtual else "iOS")
    return dict(alias=hmac.new(key,row["id"].encode(),hashlib.sha256).hexdigest()[:24],
                kind=kind,system=version.group(),screen=screen,tests=["integration","accessibility","golden"]+
                ([] if virtual else ["performance"]),online=row.get("isSupported") is True,
                authorized=authorized,observed=now())


if __name__=="__main__":
    import argparse, subprocess
    from pathlib import Path
    p=argparse.ArgumentParser(description="Read a local Flutter device profile. Only transfer the JSON line.")
    p.add_argument("index",type=int)
    p.add_argument("screen",type=screen_name,choices=["compact","medium","wide"])
    p.add_argument("--authorized",action="store_true")
    args=p.parse_args()
    secret=Path.home()/".factory-device-key"
    if not secret.exists():
        import os
        with os.fdopen(os.open(secret,os.O_CREAT|os.O_EXCL|os.O_WRONLY,0o600),"wb") as out:
            out.write(secrets.token_bytes(32))
    require(not secret.is_symlink() and secret.stat().st_size==32)
    rows=json.loads(subprocess.check_output(["flutter","devices","--machine"],timeout=45))
    require(0<=args.index<len(rows))
    print(json.dumps(profile(rows[args.index],args.screen,secret.read_bytes(),args.authorized)))
