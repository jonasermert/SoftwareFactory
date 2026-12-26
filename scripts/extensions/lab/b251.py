"""Accessibility in everyday life · 251–260."""
from collections import Counter

TITLE = "Accessibility in everyday life"


def semantics(nodes):
    """Capture roles, actions and states of a Flutter test tree with anonymized identifiers."""
    return [{k:n[k] for k in ("role","actions","enabled","checked") if k in n} for n in nodes]


def labels(actions):
    """Examine multiple equally named actions within a list for distinguishable semantics."""
    return [list(x) for x,n in Counter((a,b.strip().casefold()) for a,b in actions).items() if n>1]


def focus(initial, tabs, exit):
    """Tab, Switch tab, input and escape against defined scenarios."""
    path=[]
    while initial in tabs and initial not in path and initial!=exit:
        path.append(initial)
        initial=tabs[initial]
    return dict(order=path,trap=initial in path,reached=initial==exit)


def focus_pixels(before, after):
    """Put focused and non-focused representation over the same widget geometry."""
    if isinstance(before,dict) and isinstance(after,dict):
        from scripts.extensions.p078 import compare,png
        w,h=before["size"]
        if (type(w) is not int or type(h) is not int or min(w,h)<1 or w*h>5000
            or before["size"]!=after["size"] or not before["widget"] or before["widget"]!=after["widget"]):
            raise ValueError("different widget geometry")
        a,b=(bytes.fromhex(item["rgba"]) for item in (before,after))
        if len(a)!=4*w*h or len(b)!=len(a):
            raise ValueError("geometry")
        changed,bounds,diff=compare(a,b,w)
        return dict(changed=changed,bounds=bounds,missingFocus=not changed,diffPng=png(w,h,diff))
    if len(before)!=len(after) or not before:
        raise ValueError()
    return sum(a!=b for a,b in zip(before,after))


def contrast(fg, bg, alpha):
    """Evaluate text and background colors including transparency and state overlays."""
    def lum(rgb):
        if len(rgb)!=3 or not all(0<=c<=255 for c in rgb):
            raise ValueError()
        linear=[v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in (c/255 for c in rgb)]
        return sum(a*b for a,b in zip(linear,[.2126,.7152,.0722]))
    if len(fg) != 3 or not all(type(c) in (float, int) and 0 <= c <= 255 for c in fg):
        raise ValueError()
    if not 0<=alpha<=1:
        raise ValueError()
    x,y=sorted([lum(bg),lum([a*alpha+b*(1-alpha) for a,b in zip(fg,bg)])])
    return round((y+.05)/(x+.05),2)


def targets(platform, rects):
    """Apply Flutter accessibility guidelines with platform-specific targets to registered views."""
    return [k for k,(w,h) in rects.items() if min(w,h)<{"ios":44,"android":48}[platform]]


def clipping(nodes):
    """Combining multi-line titles and dynamic text scaling in forms and navigation."""
    return [dict(node=n,scale=s,missing=h-space) for n,h,space,s in nodes if h>space]


def talkback(expected, heard):
    """Offer a guided manual sample with expected announcements, gestures and device profile."""
    if isinstance(expected,dict):
        steps=expected["steps"]
        profile=expected["profile"]
        if not profile.strip() or not steps or len(steps)!=len(heard):
            raise ValueError("profile or steps")
        return dict(profile=profile,results=[dict(step=i,gesture=step["gesture"],
                    expected=step["label"],actual=actual,matched=actual==step["label"])
                    for i,(step,actual) in enumerate(zip(steps,heard),1)])
    missing=[]
    cursor=0
    for word in expected:
        if word in heard[cursor:]:
            cursor=heard.index(word,cursor)+1
        else:
            missing.append(word)
    return missing


def voiceover(required, evidence, steps):
    """Record rotor behavior, headings and form errors separately for iOS and macOS."""
    return [[p,s] for p in required for s in steps if [p,"device",s] not in evidence]


def triage(items):
    """Transfer blocked core processes, affected platforms and existing replacement routes into a task list."""
    groups={}
    for cause,platform,block in items:
        row=groups.setdefault(cause,dict(blocking=False,targets=[]))
        row["blocking"] |= block
        if platform not in row["targets"]:
            row["targets"].append(platform)
    return sorted(groups.items(),key=lambda x:not x[1]["blocking"])


TOOLS = {
    251: (455, "Export Semantic Tree Per View", semantics, "{\"nodes\":[{\"role\":\"password\",\"value\":\"private\",\"actions\":[\"focus\"],\"enabled\":true}]}"),
    252: (456, "Check labels with context", labels, "{\"actions\":[[\"cart\",\"delete\"],[\"cart\",\"delete\"],[\"home\",\"delete\"]]}"),
    253: (457, "Keyboard paths are automatically executed", focus, "{\"initial\":\"a\",\"tabs\":{\"a\":\"b\",\"b\":\"a\"},\"exit\":\"close\"}"),
    254: (458, "Compare Visible Focus", focus_pixels, "{\"before\":[0,1,1],\"after\":[0,1,1]}"),
    255: (460, "Measure contrast for real state colors", contrast, "{\"fg\":[0,0,0],\"bg\":[255,255,255],\"alpha\":0.5}"),
    256: (459, "Test operating surfaces via Flutter guidelines", targets, "{\"platform\":\"ios\",\"rects\":{\"icon\":[24,24],\"wrapper\":[48,48]}}"),
    257: (461, "Test text enlargement with real content", clipping, "{\"nodes\":[[\"error\",100,80,2],[\"body\",50,50,1]]}"),
    258: (462, "Documentation of Screen Reader Processes for TalkBack", talkback, "{\"expected\":[\"title\",\"action\",\"status\"],\"heard\":[\"title\",\"status\"]}"),
    259: (463, "Take VoiceOver sequences separately", voiceover, "{\"required\":[\"ios\",\"macos\"],\"evidence\":[[\"ios\",\"simulator\",\"rotor\"],[\"macos\",\"device\",\"rotor\"]],\"steps\":[\"rotor\"]}"),
    260: (464, "Prioritize accessibility findings", triage, "{\"items\":[[\"focus\",\"web\",true],[\"focus\",\"android\",true],[\"label\",\"web\",false]]}"),
}
