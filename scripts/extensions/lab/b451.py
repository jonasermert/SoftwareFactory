"""Store preparation · 451–460."""
import json
import hashlib
from pathlib import Path
import zipfile
import re


def export_store(root,destination,entries):
    """Build an offline store handoff from approved, digest-bound files."""
    root = Path(root).resolve(strict=True)
    manifest = groups(entries)
    payload = {}
    for key,files in manifest.items():
        for name,expected in files.items():
            path = (root/name).resolve(strict=True)
            if not path.is_relative_to(root) or name!=path.relative_to(root).as_posix() or ':' in name or '\\' in name:
                raise ValueError('path')
            data = path.read_bytes()
            if hashlib.sha256(data).hexdigest()!=expected:
                raise ValueError('digest')
            payload[key+'/'+name] = data
    with zipfile.ZipFile(destination,'x') as out:
        for name,data in payload.items():
            out.writestr(name,data)
        out.writestr('manifest.json',json.dumps(manifest,sort_keys=True))

TITLE = "Store preparation"


def listing(texts):
    """Save name, short text, description and version notes as editable drafts."""
    if "stores" in texts and "locales" in texts:
        return {store:listing({lang:entries.get(lang,{}) for lang in texts["locales"]})
                for store,entries in texts["stores"].items()}
    return {lang:dict(draft=d,missing=[k for k in ('name','short','description','notes') if not d.get(k,'').strip()]) for lang,d in texts.items()}


def shots(devices, locales, screens, approved):
    """Connect shared example views with device type, language and test data."""
    if len(devices)*len(locales)*len(screens)>512:
        raise ValueError('size')
    approved = {name:(value.get("fixture") if isinstance(value,dict) else value)
                for name,value in approved.items() if not isinstance(value,dict)
                or (value.get("private") is False and value.get("approved") is True)}
    return [[d,l,s,approved[s]] for d in devices for l in locales for s in screens if approved.get(s)]


def dimensions(version, size, minimum, ratio, max_bytes):
    """Compare dimensions, aspect ratio and file size with versioned specifications."""
    w,h,b = size
    if min(w,h,*ratio) <= 0:
        raise ValueError("invalid dimensions")
    if (w-h)*(ratio[0]-ratio[1]) < 0:
        return dict(version=version, dimensions=False, ratio=False, bytes=0<b<=max_bytes,
                    issue="orientation")
    return dict(version=version,dimensions=w>=minimum[0] and h>=minimum[1],ratio=w*ratio[1]==h*ratio[0],bytes=0<b<=max_bytes)


def icons(spec, images):
    """Check existing icon sets against platform configuration and image sizes."""
    return [p for p,wh in spec.items() if images.get(p)!=wh]


def reasons(used, hints, reasons):
    """Linking functions actually used to existing usage instructions and justifications."""
    if extra := sorted((set(hints)|set(reasons))-set(used)):
        clean = {k:v for k,v in reasons.items() if k in used}
        return dict(active={f:[key for key,source in (("hint",hints),("reason",clean))
                               if not source.get(f,"").strip()] for f in used}, stale=extra)
    return {f:[k for k,m in [('hint',hints),('reason',reasons)] if not m.get(f,'').strip()] for f in used}


def questions(types, sdks):
    """Bringing together declared data types and SDKs used as questionnaires for responsible persons."""
    index = {k:[] for k in types}
    for sdk,items in sdks.items():
        for k in items:
            index.setdefault(k,[]).append(sdk)
    return [dict(data=k,declared=k in types,sdks=v,purpose=None,retention=None) for k,v in index.items()]


def guide(steps):
    """Create a synthetic demo guide without embedded credentials."""
    return [{'reset':'Reset synthetic data','open':'Open demo mode','save':'Save a sample note','exit':'Clear demo data'}[k] for k in steps]


def diff(old, new):
    """Highlight modified text, images and technical specifications per language."""
    out = {}
    for lang in sorted(set(old)|set(new)):
        a,b = old.get(lang,{}),new.get(lang,{})
        out[lang] = sorted(k for k in set(a)|set(b) if a.get(k)!=b.get(k) or (k in a)!=(k in b))
    return {lang: fields for lang,fields in out.items() if fields}


def groups(entries):
    """Shared files separately by store and language with manifest."""
    out = {}
    for store,lang,name,h,approved in entries:
        if approved is not True:
            continue
        if not all(re.fullmatch('[a-zA-Z0-9_-]+',v) for v in (store,lang)):
            raise ValueError('group')
        group = out.setdefault(store+'/'+lang,{})
        if not name or ":" in name or chr(92) in name or any(
                part in ("", ".", "..") for part in name.split("/")):
            raise ValueError("invalid store path")
        if name in group:
            raise ValueError('duplicate')
        group[name] = h
    return out


def followup(version, items):
    """Connect queries with affected version, decision and required follow-up."""
    return [dict(question=q,decision=d,task=t) for v,q,d,t in items
            if v==version or (d and not t and str(v).isdecimal() and str(version).isdecimal()
                              and int(v)<int(version))]


TOOLS = {
    451: (640, "Manage store metadata per language", listing, "{\"texts\":{\"de\":{\"name\":\"App\",\"short\":\"Notes\",\"description\":\"Offline\"}}}"),
    452: (642, "Define Screenshot Scenarios for Stores", shots, "{\"devices\":[\"phone\"],\"locales\":[\"de\",\"en\"],\"screens\":[\"home\"],\"approved\":{\"home\":\"fixture1\"}}"),
    453: (643, "Checking image formats against project specifications", dimensions, "{\"version\":\"qa1\",\"size\":[1080,1920,2000],\"minimum\":[600,900],\"ratio\":[9,16],\"max_bytes\":1500}"),
    454: (647, "Compare app icons via variants", icons, "{\"spec\":{\"ios\":[180,180],\"android\":[192,192]},\"images\":{\"ios\":[180,180]}}"),
    455: (646, "Collecting Eligibility Statements", reasons, "{\"used\":[\"camera\",\"gps\"],\"hints\":{\"camera\":\"Scan\"},\"reasons\":{\"camera\":\"QR\"}}"),
    456: (650, "Preparing data protection information for the check", questions, "{\"types\":[\"location\"],\"sdks\":{\"maps\":[\"location\",\"device\"]}}"),
    457: (651, "Describe test access for review", guide, "{\"steps\":[\"reset\",\"open\",\"save\"]}"),
    458: (652, "Compare Store Design with Pre-Version", diff, "{\"old\":{\"de\":{\"title\":\"A\"}},\"new\":{\"de\":{\"title\":\"B\"},\"en\":{\"title\":\"C\"}}}"),
    459: (654, "Export submission package locally", groups, "{\"entries\":[[\"play\",\"de\",\"a\",\"abc\",true],[\"ios\",\"de\",\"b\",\"def\",false]]}"),
    460: (655, "Track Store queries", followup, "{\"version\":\"1\",\"items\":[[\"1\",\"privacy\",\"update\",\"copy\"],[\"2\",\"icon\",null,null]]}"),
}
