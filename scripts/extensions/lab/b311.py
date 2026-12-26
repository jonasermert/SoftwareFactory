"""Visual testing · 311–320."""
from hashlib import sha256
import json

TITLE = "Visual testing"


def profile(base, head):
    """Capture font files, scaling and rendering backend as a comparison profile."""
    return [k for k in sorted(set(base)|set(head)) if k not in base or k not in head or base[k]!=head[k]]


def settle(frames, limit):
    """Selected widget trees render deterministically up to stable state."""
    return next((i for i in range(1,min(limit,len(frames))) if frames[i]==frames[i-1]),"timeout")


def masks(bounds, reference, reason):
    """Save reasoned masks related to widget and resolution."""
    if isinstance(bounds, dict):
        if not bounds.get("widget") or len(bounds.get("size", [])) != 2:
            return False
        x, y, w, h = bounds["rect"]
        width, height = bounds["size"]
        if x+w > width or y+h > height:
            return False
    else:
        x, y, w, h = bounds
    return bool(reason.strip() and bounds == reference and min(x,y) >= 0 and min(w,h) > 0)


def pixels(before, after):
    """Offer color deviations and shifted edges as separate findings."""
    def edges(row):
        return [i for i in range(1,len(row)) if row[i]!=row[i-1]]
    if not before or len(before)!=len(after):
        raise ValueError()
    if isinstance(before[0], list):
        width = len(before[0])
        if not width or any(len(row) != width for row in before+after):
            raise ValueError("inconsistent image dimensions")
        changed = sum(x != y for a,b in zip(before,after) for x,y in zip(a,b))
        shifted = any(edges(a) != edges(b) for a,b in zip(before,after))
        shifted |= any(edges(a) != edges(b) for a,b in zip(zip(*before),zip(*after)))
        return dict(changed=changed, edgeShift=shifted)
    return dict(changed=sum(x!=y for x,y in zip(before,after)),edgeShift=edges(before)!=edges(after))


def density(logical, physical, ratio):
    """Assigning logical and physical dimensions for each shot visibly."""
    from math import floor
    if len(logical) != 2 or len(physical) != 2 or min(*logical, *physical, ratio) <= 0:
        return False
    return [floor(x*ratio + 0.5) for x in logical] == physical


def animation(frames, at, tolerance):
    """Save defined times of a widget animation as single images."""
    out=[]
    for t in at:
        stamp,frame=min(frames,key=lambda pair:abs(pair[0]-t))
        out.append(frame if abs(stamp-t)<=tolerance else None)
    return out


def nodes(point, rects):
    """Resolve a marked image rectangle to the associated semantic node."""
    return [k for k,x,y,w,h in rects if x<=point[0]<x+w and y<=point[1]<y+h]


def redact(pixels, regions):
    """Replace marked sensitive areas before exporting and remove metadata."""
    if not pixels or not pixels[0] or any(len(row) != len(pixels[0]) for row in pixels):
        raise ValueError("invalid image dimensions")
    if any(type(p) is not int or not 0 <= p <= 0xffffffff for row in pixels for p in row):
        raise ValueError("integer pixels required")
    out=[row.copy() for row in pixels]
    for x,y,w,h in regions:
        if min(x,y)<0 or min(w,h)<1 or y+h>len(out) or any(x+w>len(r) for r in out[y:y+h]):
            raise ValueError()
        for row in out[y:y+h]:
            row[x:x+w]=[0]*w
    return out


def approval(current, approved, reviewer, decision):
    """Assigning a reference change to a specific design decision and examiner."""
    return current == approved and all(isinstance(s, str) and s.strip()
                                       for s in (current, reviewer, decision))


def first_change(reference, history):
    """Finding the first deviant recording within a tested commit sequence."""
    return dict(first=next((k for k,v in history if v and v!=reference),None),missing=[k for k,v in history if not v])


TOOLS = {
    311: (515, "Writing and rendering for goldens", profile, "{\"base\":{\"font\":\"abc\",\"renderer\":\"skia\"},\"head\":{\"font\":\"def\",\"renderer\":\"skia\"}}"),
    312: (516, "Capture complete views as goldens", settle, "{\"frames\":[\"a\",\"b\",\"a\"],\"limit\":3}"),
    313: (517, "Masking Dynamic Image Areas", masks, "{\"bounds\":[1,2,3,4],\"reference\":[2,2,3,4],\"reason\":\"clock\"}"),
    314: (518, "Separating Colors and Geometry in the Diff", pixels, "{\"before\":[1,1,2,2],\"after\":[3,3,4,4]}"),
    315: (519, "Goldens on Device Pixel Densities Compare", density, "{\"logical\":[100,80],\"physical\":[200,160],\"ratio\":3}"),
    316: (520, "Capture animation phases", animation, "{\"frames\":[[0,\"A\"],[15,\"B\"],[31,\"C\"]],\"at\":[0,16,32],\"tolerance\":2}"),
    317: (521, "Connecting Screenshot and Semantics", nodes, "{\"point\":[4,3],\"rects\":[[\"a\",0,0,10,10],[\"b\",2,2,4,4]]}"),
    318: (522, "Image data before sharing clean", redact, "{\"pixels\":[[1,2],[3,4]],\"regions\":[[0,0,1,2]]}"),
    319: (523, "Connecting image sharing with design changes", approval, "{\"current\":\"sha2\",\"approved\":\"sha1\",\"reviewer\":\"qa\",\"decision\":\"d1\"}"),
    320: (524, "Examine visual regressions over time", first_change, "{\"reference\":\"a\",\"history\":[[\"v1\",\"a\"],[\"v2\",null],[\"v3\",\"b\"]]}"),
}
