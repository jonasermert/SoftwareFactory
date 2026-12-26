"""Operation and error diagnosis · 461–470."""
import hashlib
import json
import re

TITLE = "Operation and error diagnosis"


def import_log(raw):
    """Read in supported local error exports with app version and platform."""
    out = []
    for line in raw.splitlines():
        if line.strip():
            row = json.loads(line)
            out.append({k:row[k] for k in ('version','platform','error') if isinstance(row.get(k),str)})
            if not out[-1].get("version","").strip():
                out[-1]["version"] = None
                out[-1]["assigned"] = False
    return out


def symbols(build, available):
    """Compare Build ID and existing debug icons before resolution."""
    return [name for b,name in available if b==build and b]


def resolve(build, symbol_build, addresses, table):
    """Using matching symbols, create a cleaned view of the affected calls."""
    if not build or build!=symbol_build:
        raise ValueError('build')
    return [table.get(a,'unknown').replace(chr(92),'/').split('/')[-1].split('?')[0] for a in addresses]


def fingerprint(error, component, frames):
    """Connecting cleaned stack frames, exception type and component to form a stable signature."""
    error = re.sub(r"(?i)\b(user_?id|uid)\s*[:=]\s*[^,;\s]+", "user_id=?", error)
    clean = [re.sub(r'(:[0-9]+)+$','',f.split('?')[0].replace(chr(92),'/').split('/')[-1]) for f in frames]
    return hashlib.sha256(json.dumps([error,component,clean]).encode()).hexdigest()


def sessions(old, new):
    """Compare error groups and the number of affected sessions with the previous version."""
    def counts(rows):
        out = {}
        for k,s in rows:
            out.setdefault(k,set()).add(s)
        return {k:len(v) for k,v in out.items()}
    if isinstance(new, dict):
        minimum = new["minimum"]
        if type(minimum) is not int or minimum <= 0:
            raise ValueError("minimum")
        a,b = counts(old),counts(new["rows"])
        return {key:dict(previous=a.get(key,0),current=b.get(key,0),
                         delta=b.get(key,0)-a.get(key,0),
                         uncertain=min(a.get(key,0),b.get(key,0)) < minimum)
                for key in sorted(a.keys() | b.keys())}
    a,b = counts(old),counts(new)
    return {k:b.get(k,0)-a.get(k,0) for k in sorted(set(a)|set(b))}


def startup(first_frame, interactive, times):
    """Time-assign errors in initialization, first representation and interaction."""
    if first_frame < 0 or first_frame > interactive:
        raise ValueError("invalid timestamps")
    return ['init' if t<first_frame else 'render' if t<interactive else 'interaction' for t in times]


def repro(sdk, fields):
    """Prepare a minimal local example with abstracted input and matching SDK version."""
    return dict(sdk=sdk,fixture={k:{str:'sample',int:1,float:1.0,bool:False,list:[],dict:{}}.get(type(v)) for k,v in fields.items()})


def regression(case, before, after):
    """Bind previously failing and subsequently passing test to the same case."""
    return bool(case and case==before[0]==after[0] and before[1]==after[1] and before[2]=='failure' and after[2]=='success')


def timeline(incident, window, events, confirmed):
    """Show proximity and explicitly confirmed relationships separately."""
    return [dict(event=e,near=abs(t-incident)<=window,confirmed=e in confirmed) for e,t in events]


def postmortem(events, gaps, actions):
    """Document timeline, response, identified gaps and responsible follow-up."""
    if any(len(row)==4 for row in actions):
        current = [row[:3] for row in actions if len(row)==3 or row[3] != "done"]
        result = postmortem(events, gaps, current)
        result["pending"] = [row[2] for row in current if row[2]]
        return result
    return dict(timeline=sorted(events),tasks=actions,unowned=[g for g in gaps if not any(k==g and owner and task for k,owner,task in actions)])


TOOLS = {
    461: (657, "Importing Adjusted Crash Reports", import_log, "{\"raw\":\"{\\\"version\\\":\\\"1\\\",\\\"platform\\\":\\\"web\\\",\\\"error\\\":\\\"StateError\\\",\\\"secret\\\":\\\"x\\\"}\"}"),
    462: (659, "Finding icon information about the build", symbols, "{\"build\":\"abc\",\"available\":[[\"def\",\"debug1\"],[\"abc\",\"debug2\"]]}"),
    463: (660, "Dissolve Dart Stacktraces Locally", resolve, "{\"build\":\"a\",\"symbol_build\":\"a\",\"addresses\":[\"0x10\",\"0x20\"],\"table\":{\"0x10\":\"package:demo/a.dart:12\"}}"),
    464: (663, "Grouping errors by cause", fingerprint, "{\"error\":\"StateError\",\"component\":\"auth\",\"frames\":[\"a.dart:12:33\"]}"),
    465: (664, "Regressions after release", sessions, "{\"old\":[[\"a\",\"1\"]],\"new\":[[\"a\",\"2\"],[\"a\",\"2\"],[\"b\",\"1\"]]}"),
    466: (668, "Separating start errors from runtime errors", startup, "{\"first_frame\":400,\"interactive\":600,\"times\":[50,500,700]}"),
    467: (672, "Reproduction project derived from an error", repro, "{\"sdk\":\"3.8.0\",\"fields\":{\"amount\":45,\"label\":\"personal\"}}"),
    468: (670, "Fixing errors with regression testing", regression, "{\"case\":\"a\",\"before\":[\"a\",\"login\",\"failure\"],\"after\":[\"a\",\"login\",\"success\"]}"),
    469: (675, "Connecting operational incidents with app releases", timeline, "{\"incident\":100,\"window\":10,\"events\":[[\"release\",95],[\"config\",75]],\"confirmed\":[\"config\"]}"),
    470: (677, "Transform debriefing into improvements", postmortem, "{\"events\":[[2,\"fix\"],[1,\"alarm\"]],\"gaps\":[\"test\"],\"actions\":[[\"test\",\"sam\",\"add case\"]]}"),
}
