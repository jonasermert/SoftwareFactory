"""Phase 80 · Compare start time, image setup and memory consumption of Flutter apps."""
from statistics import median,pstdev
from math import ceil,isfinite
from .common import card,choice,report,json_field,require,digest
from scripts.stability import name,sha

TITLE = "Flutter measurement series"
METRICS=("coldMs","frameMs","memoryMiB")


def stats(values,warm):
    require(type(warm) is int and 0<=warm<=len(values))
    sample=sorted(values[warm:])
    require(all(type(x) in (float,int) and isfinite(x) and x>=0 for x in sample))
    return dict(n=len(sample),median=median(sample),p95=sample[ceil(.95*len(sample))-1],
                deviation=round(pstdev(sample),3)) if len(sample)>=3 else None


def measure(row):
    require(row["mode"] in ("profile","release") and row["deviceKind"] in ("hardware","emulator"))
    keys=("scenario","mode","deviceKind","device","method")
    return dict(profile={k:name(row[k]) for k in keys},head=sha(row["commit"]),warmup=row["warmup"],
                metrics={k:stats(row[k],row["warmup"]) if row.get(k) else None for k in METRICS})


def compare(base,current,limits):
    if base["profile"]!=current["profile"] or base.get("warmup")!=current.get("warmup"):
        return ["Non-comparable environment"]
    result=[]
    for k in METRICS:
        x,y=base["metrics"][k],current["metrics"][k]
        if not x or not y:
            result.append(k+" · Too few measurements")
            continue
        result.append(f"{k} · n={y['n']} · Median {y['median']} · σ {y['deviation']} · p95 {y['p95']} · Δ {y['p95']-x['p95']:+.2f} · Limit {limits[k]} · "+
                      ("Exceeding" if y["p95"]>limits[k] else "eingehalten"))
    return result


def panel(c):
    if c.operator:
        yield card("Import of measurement","At least three values after the warm-up period.",
            actions=[choice("Comparisons","compare",**{"Enter JSON":"base, current, limits"})])
    if c.op=="compare":
        raw=json_field(c)
        a,b=measure(raw["base"]),measure(raw["current"])
        limits=raw["limits"]
        require(set(limits)==set(METRICS) and all(0<=v<=10**9 for v in limits.values()))
        c.save("metrics",digest(b),dict(base=a,current=b,limits=limits))
    for value in c.all("metrics"):
        current=value["current"]
        yield report(current["head"],value,str(current["profile"]),f"Warm-up phase · {current['warmup']}",*compare(**value))


def android_sample(start,mem,frames):
    import re
    def number(pattern,text):
        match=re.search(pattern,text)
        return int(match[1]) if match else None
    ram=number(r"TOTAL PSS:\s*(\d+)",mem)
    return number(r"TotalTime:\s*(\d+)",start),ram/1024 if ram is not None else None,number(r"95th percentile:\s*(\d+)ms",frames)


def example(t):
    t.assertEqual(android_sample("TotalTime: 321","TOTAL PSS: 2048","95th percentile: 24ms"),(321,2,24))
    t.assertEqual(stats([900,1,2,100],1)["p95"],100)
    t.assertIsNone(stats([1],0))
    t.assertIn("Non-comparable environment",compare({"profile":"a"},{"profile":"b"},{}))

if __name__=="__main__":
    import argparse,json,re,subprocess,time
    parser=argparse.ArgumentParser(description="Repeated cold starts of your own Android test app. Quits the app before every launch.")
    for field in ("component","commit","mode","alias","scenario"):
        parser.add_argument(field)
    parser.add_argument("--approved-test-device",required=True)
    parser.add_argument("--samples",type=int,default=5)
    args=parser.parse_args()
    require(re.fullmatch(r"[a-zA-Z][\w.]+/[\w.]+",args.component) and 4<=args.samples<=30)
    package=args.component.split("/")[0]
    def adb(*cmd):
        return subprocess.check_output(["adb","-s",args.approved_test_device,"shell",*cmd],text=True,timeout=60)
    emulator=adb("getprop","ro.kernel.qemu").strip()=="1"
    result=dict(deviceKind="emulator" if emulator else "hardware",device=name(args.alias),
                scenario=name(args.scenario),method="Android TotalTime PSS gfxinfo-p95",mode=args.mode,
                commit=sha(args.commit),warmup=1)
    measure(result)
    rows=[]
    for _ in range(args.samples):
        start=adb("am","start","-S","-W","-n",args.component)
        require("Status: ok" in start)
        time.sleep(2)
        rows.append(android_sample(start,adb("dumpsys","meminfo",package),adb("dumpsys","gfxinfo",package)))
    for k,values in zip(("coldMs","memoryMiB","frameMs"),zip(*rows)):
        result[k]=list(values) if None not in values else []
    print(json.dumps(result))
