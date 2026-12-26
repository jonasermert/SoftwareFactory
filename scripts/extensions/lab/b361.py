"""Devices and platform channels · 361–370."""
import json

TITLE = "Devices and platform channels"


def channels(calls, registered):
    """Capture channel names, methods and registered counterparts per platform."""
    return [[c,p] for c,platforms in calls.items() for p in platforms if c not in registered.get(p,[])]


def codec(dart, native):
    """Compare arguments and answers via defined codec examples between Dart and native adapters."""
    def compare(key, expected, actual):
        if type(expected) != type(actual):
            return [key + ":type"]
        if isinstance(expected, dict):
            issues = []
            for name in sorted(expected.keys() | actual.keys()):
                path = key + "." + name
                if name not in actual:
                    issues.append(path + ":missing")
                elif name not in expected:
                    issues.append(path + ":extra")
                else:
                    issues.extend(compare(path, expected[name], actual[name]))
            return issues
        if isinstance(expected, list):
            if len(expected) != len(actual):
                return [key + ":length"]
            return [issue for i, value in enumerate(expected)
                    for issue in compare(f"{key}[{i}]", value, actual[i])]
        return [] if expected == actual else [key + ":value"]

    result = []
    for key in ("args", "reply"):
        if key not in native:
            result.append(key + ":missing")
        elif isinstance(dart[key], dict):
            result.extend(compare(key, dart[key], native[key]))
        elif json.dumps(dart[key], sort_keys=True) != json.dumps(native[key], sort_keys=True):
            result.append(key)
    return result


def fake(scenario):
    """Offer cancellation, lack of authorization and unavailable functions as fake responses."""
    if scenario == "MissingPluginException":
        return dict(error="unavailable", result=None, fallback="manual")
    return dict(error={'denied':'permission_denied','cancel':'cancelled','missing':'unavailable'}[scenario],result=None)


def streams(events):
    """Track login, repeated events and log-out per stream."""
    live,counts,bad = set(),{},[]
    for i,(key,event) in enumerate(events):
        if event=='listen' and key not in live:
            live.add(key)
        elif event=='cancel' and key in live:
            live.remove(key)
        elif event=='data' and key in live:
            counts[key] = counts.get(key,0)+1
        else:
            bad.append(i)
    return dict(leaks=sorted(live),counts=counts,invalid=bad)


def permission(actions):
    """First question, rejection, permanent rejection and return from settings model as scenarios."""
    trace = ['ask']
    for action in actions:
        trace.append({'ask':{'deny':'denied','allow':'granted'},'denied':{'block':'blocked','allow':'granted','deny':'denied'},'blocked':{'settings_grant':'granted','settings_back':'blocked'}}[trace[-1]][action])
    return trace


def capture(hex_bytes):
    """Provide a local image adapter for recording, aborting and invalid format."""
    if isinstance(hex_bytes, dict):
        state = capture(hex_bytes["next"])
        return dict(status=state, preview=hex_bytes["previous"] if state in ("cancel","invalid") else state)
    if hex_bytes is None:
        return 'cancel'
    data = bytes.fromhex(hex_bytes)
    return 'png' if data.startswith(bytes.fromhex('89504e470d0a1a0a')) else 'jpeg' if data.startswith(bytes.fromhex('ffd8ff')) else 'invalid'


def locations(track):
    """feeding a reproducible position profile with changes in accuracy."""
    return [dict(time=t,lat=y,lon=x,accuracy=a) for t,y,x,a in sorted(track) if -90<=y<=90 and -180<=x<=180 and a>=0]


def messages(messages):
    """Test messages passed to foreground, background and cold start."""
    seen,result = set(),[]
    for key,state in messages:
        if key not in seen:
            result.append([key,{'foreground':'onMessage','background':'backgroundHandler','cold':'getInitialMessage'}[state]])
            seen.add(key)
    return result


def contract(dart, before, after):
    """Test Dart Contract and Platform Implementation Before and After a Plugin Switch."""
    if "platforms" in dart:
        return {device: contract(methods, before.get(device, {}), after.get(device, {}))
                for device, methods in dart["platforms"].items()}
    return {k:[before.get(k),after.get(k)] for k,v in dart.items() if before.get(k)!=v or after.get(k)!=v}


def proofs(runs):
    """Separate fakes, emulator samples and real hardware results per function."""
    out = {}
    for feature,kind,result in runs:
        out.setdefault(feature,{'fake':[],'emulator':[],'hardware':[]})[kind].append(result)
    return out


TOOLS = {
    361: (596, "MethodChannels lokalisieren", channels, "{\"calls\":{\"camera.capture\":[\"ios\",\"android\"]},\"registered\":{\"ios\":[\"camera.capture\"]}}"),
    362: (599, "Checking message formats", codec, "{\"dart\":{\"args\":[1],\"reply\":true},\"native\":{\"args\":[1],\"reply\":1}}"),
    363: (601, "Reproducting platform errors in tests", fake, "{\"scenario\":\"denied\"}"),
    364: (602, "Check EventChannels for clean exit", streams, "{\"events\":[[\"a\",\"listen\"],[\"a\",\"data\"],[\"a\",\"data\"],[\"a\",\"cancel\"],[\"a\",\"data\"]]}"),
    365: (605, "Systematic testing of authorization dialogs", permission, "{\"actions\":[\"deny\",\"block\",\"settings_grant\"]}"),
    366: (606, "Check camera sequences with test images", capture, "{\"hex_bytes\":\"89504e470d0a1a0a\"}"),
    367: (609, "Check location functions with synthetic routes", locations, "{\"track\":[[2,50,11,30],[1,51,12,10]]}"),
    368: (610, "Simulate notifications locally", messages, "{\"messages\":[[\"1\",\"cold\"],[\"1\",\"foreground\"],[\"2\",\"background\"]]}"),
    369: (613, "Native plugins will acceptance after upgrade", contract, "{\"dart\":{\"read\":\"String\"},\"before\":{\"read\":\"String\"},\"after\":{\"read\":\"int\"}}"),
    370: (615, "Presenting device functions as a compatibility matrix", proofs, "{\"runs\":[[\"gps\",\"fake\",\"ok\"],[\"gps\",\"hardware\",\"failed\"]]}"),
}
