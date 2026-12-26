"""A project-scoped directory. No address discovery or inbound listeners."""
import argparse
from datetime import datetime,timezone
import json
from pathlib import Path
import time
from uuid import uuid4

from scripts.ops_core import require,card,button,CHECKS
from scripts.stability import name

TTL=300


def capabilities(raw):
    require(raw["os"] in ("Windows","Darwin","Linux") and raw["arch"] in ("amd64","arm64"))
    require(type(raw["slots"]) is int and 1<=raw["slots"]<=64)
    require(isinstance(raw["actions"],list) and set(raw["actions"])<=set(CHECKS))
    require(isinstance(raw["sdks"],dict) and set(raw["sdks"])<={"git","dart","flutter","python"})
    return dict(os=raw["os"],arch=raw["arch"],slots=raw["slots"],
                sdks={k:name(v) for k,v in raw["sdks"].items()},actions=sorted(set(raw["actions"])))


# Keep the existing connection available for results while admission is closed.
def heartbeat(node, data, now):
    clock = data.get("sentAt")
    if clock is not None:
        require(type(clock) is int and 0 <= clock < 10**12)
        node["clockDelta"] = now - clock
    load = data.get("loadPercent")
    if load is not None:
        require(type(load) is int and 0 <= load <= 100)
        node["loadPercent"] = load
        if load >= 90:
            node["overloaded"] = True
        elif load <= 70:
            node["overloaded"] = False


def admission(node):
    issues = []
    if abs(node.get("clockDelta", 0)) > 30:
        issues.append("time deviation over 30 s · Checking clocks and connection")
    if node.get("overloaded"):
        issues.append("Overload · new contracts with a maximum of 70 %")
    if node.get("drain"):
        issues.append("Expiry date · Complete only current contracts")
    return issues


def reasons(node,request,now):
    faults=admission(node)
    if node["project"]!=request["project"] or node["state"]!="active":
        faults.append("Project release missing or paused")
    if not node["verified"]:
        faults.append("Unchecked information")
    if not 0<=now-node["seen"]<TTL:
        faults.append("Response outdated")
    if node["free"]<1:
        faults.append("No free space")
    for k in ("arch","os"):
        if request.get(k) and node[k]!=request[k]:
            faults.append(k+" does not fit")
    for sdk,v in request.get("sdks",{}).items():
        if not node["sdks"].get(sdk) or v and node["sdks"][sdk]!=v:
            faults.append(sdk+" Missing or deviating")
    if not set(request["actions"])<=set(node["actions"]):
        faults.append("Test action not applicable")
    return faults


def public(node):
    return {k:node[k] for k in ("id","project","name","os","arch","actions","sdks","free","slots","state","seen","verified","loadPercent","clockDelta","overloaded","drain") if k in node}


def panel(c):
    if c.op:
        c.access(admin=True)
        if c.op=="add":
            ident=uuid4().hex
            caps=capabilities(json.loads(c.fields["Skills JSON"]))
            n=dict(caps,id=ident,name=name(c.fields["Name"]),project=c.key,verified=False,seen=0,
                   state="active",free=caps["slots"])
        else:
            ident=c.ref
            n=c.get("machine",ident)
            require(n and n["state"]!="removed")
            if c.op in ("drain","admit"):
                n["drain"] = c.op == "drain"
            elif c.op=="verify":
                if c.get("pair",ident,{}).get("state")=="connected":
                    require(0<=time.time()-n["seen"]<TTL,"First request current feedback.")
                else:
                    n["seen"]=int(time.time())
                n["verified"]=True
            else:
                require(c.op in ("pause","resume","remove"))
                n["state"]={"pause":"paused","resume":"active","remove":"removed"}[c.op]
                if c.op=="remove":
                    c.db.execute("DELETE FROM operations WHERE project=? AND kind='pair' AND id=?",(c.key,ident))
        c.save("machine",ident,n)
    if c.admin:
        yield card("Computer for "+c.key,actions=[button("Registration","add",fields={"Name":"Pi",
            "Skills JSON":'{"os":"Linux","arch":"arm64","slots":1,"sdks":{"git":"2.45"},"actions":["commit","tree","whitespace"]}'})])
    nodes=[public(n) for n in c.all("machine") if n["state"]!="removed"]
    for n in nodes:
        ident=n["id"]
        buttons=[button("Confirming information","verify",ident),
                 button("Contracts shall be subject to","admit",ident) if n.get("drain") else button("Leave to run-off","drain",ident),
                 button("Pause","pause",ident) if n["state"]=="active" else button("Resume","resume",ident),
                 button("Remove","remove",ident)]
        yield card(n["name"]+" · "+n["state"],ident,n["os"]+" · "+n["arch"],
                   "SDKs · "+json.dumps(n["sdks"]),", ".join(n["actions"]),
                   f"Free · {n['free']} / {n['slots']}",
                   "Last · "+str(n["loadPercent"])+" %" if "loadPercent" in n else "Last unknown",
                   "Time difference in reception · "+str(n["clockDelta"])+" s" if "clockDelta" in n else "Time difference unknown",
                   datetime.fromtimestamp(n["seen"],timezone.utc).isoformat() if n["seen"] else "No feedback yet",
                   *reasons(n,dict(project=c.key,actions=[],sdks={}),time.time()),actions=buttons if c.admin else [])
    for job in c.all("run"):
        req=dict(project=c.key,actions=job["checks"],sdks={"git":""},run=job["id"])
        yield card("Eligibility · "+job["id"],*[n["name"]+" · "+(", ".join(reasons(n,req,time.time())) or "eligible")
                   for n in nodes],export=json.dumps(dict(request=req,nodes=nodes),indent=2))


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("file",type=Path)
    data=json.loads(parser.parse_args().file.read_text())
    print(json.dumps({n["id"]:reasons(n,data["request"],time.time()) for n in data["nodes"]},indent=2))
