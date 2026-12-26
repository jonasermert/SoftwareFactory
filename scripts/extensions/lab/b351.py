"""Web and desktop · 351–360."""
from urllib.parse import urljoin, urlsplit, unquote
from tempfile import TemporaryDirectory
from pathlib import Path

TITLE = "Web and desktop"


def outputs(files, flags):
    """Capture JavaScript and WebAssembly outputs with the flags used."""
    if isinstance(flags, dict):
        supported = set(flags["supported"])
        result = outputs(files, flags["args"])
        result["skipped"] = {target: "unsupported" for target in ("js","wasm") if target not in supported}
        return result
    return dict(flags=flags,outputs={k:[p for p in files if p.endswith('.'+k)] for k in ('js','wasm')})


def loading(profiles):
    """Capture load time, loaded bytes and first operable view for defined browser profiles."""
    return {p:dict(load_ms=l-s,interactive_ms=i-s,bytes=sum(sizes)) for p,(s,l,i,sizes) in profiles.items() if s<=l<=i}


def links(base, links, files):
    """Check base URL, assets and relative links with a local subpath."""
    if not base.startswith('/') or not base.endswith('/') or '..' in base or '//' in base:
        raise ValueError('base')
    bad = []
    for link in links:
        url = urlsplit(urljoin('https://localhost'+base,unquote(link)))
        if url.scheme != "https" or url.netloc!='localhost' or not url.path.startswith(base) or url.path[len(base):] not in files:
            bad.append(link)
    return bad


def stale(previous, current, observed):
    """Load two local builds in the same browser profile and compare their asset versions."""
    return [p for p in sorted(set(previous) | set(current))
            if (p in current) != (p in observed) or current.get(p) != observed.get(p)]


def dialog(content, save, cancel):
    """Check Open, Cancel and Save with Temporary Files via a Test Adapter."""
    with TemporaryDirectory() as d:
        filename = 'sample.txt'
        if isinstance(content, dict):
            filename = content["name"]
            content = content["text"]
            if not filename or filename in (".","..") or any(c in filename for c in ("/",chr(92),":")):
                raise ValueError("filename")
        p = Path(d)/filename
        p.write_text(content,encoding='utf8')
        opened = p.read_text(encoding='utf8')
        if cancel is False:
            p.write_text(save,encoding='utf8')
        return dict(opened=opened,after=p.read_text(encoding='utf8'))


def window(point, monitors):
    """Match stored positions with simulated monitor surfaces and scaling."""
    if not monitors or any(min(w,h,s) <= 0 for _,_,w,h,s in monitors):
        raise ValueError("invalid monitor")
    x,y = point
    return point if any(l<=x<l+w/s and t<=y<t+h/s for l,t,w,h,s in monitors) else monitors[0][:2]


def keys(shortcuts, editing, focus):
    """Capture conflicts between app acronyms and text editing in focused fields."""
    return [k for k in shortcuts if focus and k.lower() in {s.lower() for s in editing}]


def installer(isolated, events):
    """Log installation, update and removal on an isolated Windows test profile."""
    steps = []
    failures = []
    for event in events:
        name, code = event[:2]
        steps.append(name)
        if type(code) is not int or code != 0:
            failures.append(name)
        if name == "update" and (len(event) != 4 or not event[2] or event[2] != event[3]):
            if name not in failures:
                failures.append(name)
    return dict(complete=isolated is True and steps==["install","update","remove"] and not failures,
                failures=failures)


def linux(required, libraries, desktop):
    """Checking required libraries and desktop entries of a local bundle."""
    return dict(missing=sorted(set(required)-set(libraries)),desktop=desktop.startswith('[Desktop Entry]') and 'Type=Application' in desktop.splitlines() and any(x.startswith('Exec=') and x[5:].strip() for x in desktop.splitlines()))


def parity(fixture, expected, results):
    """Compare core functions with identical test data and expected results."""
    return {p:[k for k,v in expected.items() if f!=fixture or k not in actual or type(actual[k]) is not type(v) or actual[k]!=v] for p,(f,actual) in results.items()}


TOOLS = {
    351: (577, "Differentiate web build goals", outputs, "{\"files\":[\"main.dart.js\",\"main.dart.wasm\"],\"flags\":[\"--wasm\"]}"),
    352: (580, "Measure Web Launch and First Interaction", loading, "{\"profiles\":{\"mobile\":[0,12,23,[100,200]]}}"),
    353: (581, "Testing Web Deployment under Subpaths", links, "{\"base\":\"/demo/\",\"links\":[\"assets/a\",\"/b\",\"../c\"],\"files\":[\"assets/a\"]}"),
    354: (584, "Cache changes after web update", stale, "{\"previous\":{\"a\":\"1\"},\"current\":{\"a\":\"2\"},\"observed\":{\"a\":\"1\"}}"),
    355: (585, "Test file selection on desktop", dialog, "{\"content\":\"hello\",\"save\":\"new\",\"cancel\":true}"),
    356: (586, "Check window condition for changing monitors", window, "{\"point\":[1500,100],\"monitors\":[[0,0,1920,1080,2]]}"),
    357: (588, "Check desktop shortcuts on platform", keys, "{\"shortcuts\":[\"Ctrl+C\",\"Ctrl+B\"],\"editing\":[\"ctrl+c\"],\"focus\":true}"),
    358: (590, "Testing Windows installation package", installer, "{\"isolated\":true,\"events\":[[\"install\",0],[\"update\",1],[\"remove\",0]]}"),
    359: (595, "Exploring Linux Runtime Dependencies", linux, "{\"required\":[\"libgtk.so\"],\"libraries\":[],\"desktop\":\"[Desktop Entry]\\nType=Application\\nExec=app\"}"),
    360: (592, "Decreasing desktop and web parity", parity, "{\"fixture\":\"one\",\"expected\":{\"login\":true},\"results\":{\"windows\":[\"one\",{\"login\":true}],\"web\":[\"two\",{\"login\":true}]}}"),
}
