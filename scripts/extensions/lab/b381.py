"""Documentation and package quality · 381–390."""
import re

TITLE = "Documentation and package quality"


def docs(source):
    """List missing descriptions of exported classes and methods with source locations."""
    out,documented = [],False
    for i,line in enumerate(source.splitlines(),1):
        text = line.strip()
        if text.startswith('///'):
            documented = True
            continue
        if text.startswith('@'):
            continue
        text = re.sub(r"^(?:(?:abstract|base|sealed|final|interface|static|external)\s+)+", "", text)
        if re.match(r"^(?:return|throw|await|yield)\b", text):
            documented = False
            continue
        match = re.match(r'(?:class|enum|mixin|[A-Za-z][\w<>?]*)\s+([A-Za-z]\w*)\s*(?:\(|\{|extends|implements)',text)
        if match and not documented:
            out.append([i,match[1]])
        documented = False
    return out


def doc_build(required, sdk, files, exit_code):
    """Create HTML documentation of a selected package with a bound SDK."""
    if isinstance(files, dict):
        result = doc_build(required, sdk, files["paths"], exit_code)
        result["unresolved"] = files.get("unresolved", {})
        result["usable"] &= not result["unresolved"]
        return result
    return dict(usable=bool(required) and sdk==required and type(exit_code) is int and exit_code==0 and 'doc/api/index.html' in files,html=sum(f.endswith('.html') for f in files))


def snippets(markdown):
    """Format and analyze marked code blocks in a temporary project."""
    return {f"snippet_{i}.dart":v for i,v in enumerate(re.findall(r"```dart check\r?\n(.*?)\r?\n```",markdown,re.S),1)}


def example(candidate, resolved, path, exit_code):
    """Run the example project with an isolated path reference to the candidate."""
    return dict(matched=bool(candidate and candidate==resolved and path=='..'),passed=exit_code==0)


def changelog(version, items):
    """Assign user-relevant changes, migrations and error corrections to a draft."""
    items = [(kind, value) for kind, value in items
             if kind.strip().casefold() not in ("internal", "intern", "private")]
    return '\n'.join(['## '+version]+['### '+k+'\n'+'\n'.join('- '+v for t,v in items if t==k) for k in sorted({k for k,v in items})])


def bump(current, removed, added, compatible):
    """Bringing API Difference and Proof of Compatibility together in a SemVer proposal."""
    a,b,c = map(int,current.split('.'))
    if removed or not compatible:
        return f'{a+1}.0.0' if a else f'0.{b+1}.0'
    return f'{a}.{b+1}.0' if added else f'{a}.{b}.{c+1}'


def size(files, excluded):
    """Check the expected file list and sizes of a package before the publish-dry run."""
    from .b391 import exclude
    blocked = set(exclude(files))
    included = {}
    for path, length in files.items():
        normalized = path.replace(chr(92), "/")
        if type(length) is not int or length < 0 or ".." in normalized.split("/"):
            raise ValueError("invalid package entry")
        if path not in blocked and not normalized.startswith(tuple(excluded)):
            included[path] = length
    return dict(bytes=sum(included.values()),files=included)


def licenses(locked, found):
    """Assign existing license files to the resolved package versions."""
    return {p:(found.get(p+'@'+v) or None) for p,v in locked.items()}


def warnings(output):
    """Run local package check without upload and turn alerts into tasks."""
    return [[i,l.strip()] for i,l in enumerate(output.splitlines(),1) if l.strip().lower().startswith(('warning','error'))]


def handoff(version, evidence):
    """Bundle version, documentation, example, license information and checksums in one handover."""
    return dict(version=version,missing=[k for k in ('docs','example','license','checksum') if not version or evidence.get(k)!=version])


TOOLS = {
    381: (634, "Evaluate public Dart documentation", docs, "{\"source\":\"class App {\\n  void load() {}\\n}\"}"),
    382: (638, "Creating Dartdoc Locally", doc_build, "{\"required\":\"3.8\",\"sdk\":\"3.8\",\"files\":[\"doc/api/index.html\"],\"exit_code\":0}"),
    383: (639, "Check Dart Examples from Markdown", snippets, "{\"markdown\":\"```dart check\\nvoid main() {}\\n```\"}"),
    384: (644, "Test the example app against package status", example, "{\"candidate\":\"abc\",\"resolved\":\"def\",\"path\":\"..\",\"exit_code\":0}"),
    385: (641, "Prepare change log from verified changes", changelog, "{\"version\":\"1.2.0\",\"items\":[[\"Fix\",\"Save\"],[\"Migration\",\"Rename\"]]}"),
    386: (645, "Justification for the jump in version", bump, "{\"current\":\"1.2.3\",\"removed\":[\"x\"],\"added\":[],\"compatible\":false}"),
    387: (648, "Inspect package contents in advance", size, "{\"files\":{\"lib/a.dart\":123,\"build/a\":50},\"excluded\":[\"build/\"]}"),
    388: (649, "Collecting License Information for Dependencies", licenses, "{\"locked\":{\"a\":\"1\",\"b\":\"2\"},\"found\":{\"a@1\":\"LICENSE\"}}"),
    389: (653, "Publish-Dry-Run integrate", warnings, "{\"output\":\"Warning: missing README\\nok\\nERROR: failed\"}"),
    390: (656, "Prepare for package transfer to maintainers", handoff, "{\"version\":\"1\",\"evidence\":{\"docs\":\"1\",\"example\":\"1\",\"license\":\"0\"}}"),
}
