"""Performance and resources · 321–330."""
from statistics import median
from math import ceil, isfinite

TITLE = "Performance and resources"


def valid(*values):
    return all(type(v) in (float, int) and isfinite(v) and v >= 0 for v in values)


def timeline(events):
    """Transform local timeline exports into timed frame and event data."""
    invalid, accepted = [], []
    for i, row in enumerate(events):
        if not isinstance(row, dict) or not valid(row.get("ts"), row.get("dur")):
            invalid.append(i)
        else:
            accepted.append(row)
    return dict(invalid=invalid, events=sorted(accepted, key=lambda row: row["ts"]))


def frame(hz, ui, raster):
    """Per frame, determine the slower stage and the budget suitable for the display."""
    if not valid(ui, raster, *hz) or 0 in hz:
        raise ValueError("invalid frame data")
    return [dict(hz=h,slow="ui" if ui>=raster else "raster",over=max(ui,raster)>1000/h) for h in hz]


def scroll(frames, budget):
    """Run a fixed scroll sequence over a synthetic list."""
    return [[row,t-budget] for row,t in frames if t>budget]


def startup(start, first, ready):
    """Capture process start, first frame and first usability separately."""
    if not valid(start,first,ready) or not start<=first<=ready:
        raise ValueError()
    return dict(first=first-start,interactive=ready-first,total=ready-start)


def memory(bytesUsed, warmup):
    """Compare before and after values over several navigation cycles."""
    if type(warmup) is not int or not 0 <= warmup <= len(bytesUsed)-2 or not valid(*bytesUsed):
        raise ValueError("need two measurements after warmup")
    v=bytesUsed[warmup:]
    return dict(growth=v[-1]-v[0],sustained=len(v)>=3 and all(a<b for a,b in zip(v,v[1:])))


def image(images):
    """Assign source resolution, target size and estimated memory requirements per image."""
    return [dict(name=k,extraBytes=4*(w*h-a*b)) for k,w,h,a,b in images if w*h>a*b]


def isolate(main, worker, transfer):
    """Measure main isolate and outsourced calculation with the same input."""
    if not valid(main[0], worker[0], transfer):
        raise ValueError("negative elapsed time")
    if main[1] != worker[1]:
        return dict(same=False, saved=None)
    return dict(same=main[1]==worker[1],saved=main[0]-worker[0]-transfer)


def energy(baseline, candidate):
    """Linking manually exported measurement data with brightness, connection type and scenario."""
    if not valid(baseline["mWh"], candidate["mWh"]):
        raise ValueError("invalid energy")
    required = ("brightness", "net", "scenario")
    if any(baseline.get(k) is None or baseline[k] != candidate.get(k) for k in required):
        return None
    if baseline.get("device") != candidate.get("device"):
        return None
    return candidate["mWh"] - baseline["mWh"]


def outliers(values):
    """Place the raw values, robust indicators and excluded samples side by side with justification."""
    if isinstance(values,dict):
        rows=values["samples"]
        reasons={str(i):row["exclude"].strip() for i,row in enumerate(rows) if "exclude" in row}
        if not all(reasons.values()) or not valid(*(row["value"] for row in rows)):
            raise ValueError("reason required")
        accepted=[row["value"] for i,row in enumerate(rows) if str(i) not in reasons]
        return dict(raw=rows,exclusions=reasons,summary=outliers(accepted))
    if not values or not valid(*values):
        raise ValueError("empty or invalid sample")
    center=median(values)
    mad=median(abs(x-center) for x in values)
    return dict(raw=values,median=center,outliers=[x for x in values if abs(x-center)>3*mad],p95=sorted(values)[ceil(len(values)*.95)-1])


def budget(limits, values):
    """Version start, frame and memory limits per device and scenario."""
    if isinstance(limits,dict) and "thresholds" in limits:
        from scripts.extensions.common import digest
        identity=("device","journey","revision")
        if not all(limits[k] and limits[k]==values[k] for k in identity):
            raise ValueError("different profiles")
        if set(limits["thresholds"])!={"startMs","frameMs","bytes"}:
            raise ValueError("incomplete budget")
        report=budget(limits["thresholds"],values["measured"])
        return dict(report,passed=not(report["over"] or report["missing"]),profile=digest(limits))
    if not limits or not valid(*limits.values(), *values.values()):
        raise ValueError("missing limits or invalid measurements")
    return dict(over=[k for k,v in limits.items() if k in values and values[k]>v],missing=sorted(set(limits)-set(values)))


TOOLS = {
    321: (525, "Read Flutter timelines as a measurement source", timeline, "{\"events\":[{\"ts\":10,\"dur\":2,\"name\":\"Frame\"},{\"ts\":-1,\"dur\":1,\"name\":\"UI\"}]}"),
    322: (526, "Evaluate UI and raster times separately", frame, "{\"hz\":[60,120],\"ui\":10,\"raster\":6}"),
    323: (527, "Measure scrolling performance of long lists", scroll, "{\"frames\":[[1,8],[2,35],[3,12]],\"budget\":16}"),
    324: (528, "Instrumentation of start phases", startup, "{\"start\":100,\"first\":350,\"ready\":510}"),
    325: (529, "Check memory after repeated navigation", memory, "{\"bytesUsed\":[5,9,10,11,12],\"warmup\":1}"),
    326: (530, "Report large image decodings", image, "{\"images\":[[\"hero\",1024,1024,64,64]]}"),
    327: (531, "Compare isolates for computationally intensive tasks", isolate, "{\"main\":[90,\"x\"],\"worker\":[60,\"x\"],\"transfer\":10}"),
    328: (532, "Capture energy samples in a comprehensible manner", energy, "{\"baseline\":{\"brightness\":40,\"net\":\"wifi\",\"mWh\":4},\"candidate\":{\"brightness\":70,\"net\":\"wifi\",\"mWh\":8}}"),
    329: (533, "Explain outliers in benchmarks", outliers, "{\"values\":[10,11,12,10,200]}"),
    330: (534, "Setting performance budget per user journey", budget, "{\"limits\":{\"start\":500,\"frame\":16,\"ram\":100},\"values\":{\"start\":450,\"frame\":17}}"),
}
