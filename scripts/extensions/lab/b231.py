"""Navigation and Deep Links · 231–240."""
from urllib.parse import urlsplit,unquote
from fnmatch import fnmatchcase

TITLE = "Navigation and Deep Links"


def routes(nodes):
    """Bringing Static Paths, Names, Parameters and Nested Navigators Together in a Route Map."""
    if isinstance(nodes, str):
        from .route_source import read
        nodes = read(nodes)
    rows=[]
    def visit(items,parent,scope):
        for node in items:
            path=parent.rstrip("/")+"/"+node.get("path","").strip("/")
            nav=node.get("navigator",scope)
            rows.append(dict(path=path,navigator=nav,parameters=[x[1:] for x in path.split("/") if x.startswith(":")]))
            if "name" in node:
                rows[-1]["name"] = node["name"]
            visit(node.get("children",[]),path,nav)
            for branch in node.get("branches", []):
                visit(branch["children"], path, branch.get("navigator", nav))
    visit(nodes,"","root")
    return rows


def ambiguity(paths):
    """Show collisions between static segments, placeholders and nested paths at their definitions."""
    parts=[p.strip("/").split("/") for p in paths]
    return [[paths[i],paths[j]] for i,a in enumerate(parts) for j,b in enumerate(parts[:i])
            if len(a)==len(b) and all(x==y or x.startswith(":") or y.startswith(":") for x,y in zip(a,b))]


def parameters(pattern, url, integers):
    """Create valid and invalid navigation examples from route definitions."""
    a=pattern.strip("/").split("/")
    b=urlsplit(url).path.strip("/").split("/")
    if len(a)!=len(b):
        return None
    data={}
    for key,item in zip(a,b):
        if key.startswith(":") and item:
            value = unquote(item)
            if key[1:] in integers:
                if not value.removeprefix("-").isascii() or not value.removeprefix("-").isdigit():
                    return None
                value = int(value)
            data[key[1:]] = value
        elif key!=item:
            return None
    return data


def redirect(start, links):
    """Simulate login, guest mode and expired session in an isolated router test."""
    seen=[]
    while start in links and start not in seen:
        seen.append(start)
        start=links[start]
    return dict(path=seen+[start],loop=start in seen)


def back(stack, actual):
    """Expected Goals for Android Back, Browser History and Desktop Keyboard Compare."""
    expected=list(reversed(stack[:-1]))
    return dict(expected=expected,match=expected==actual)


def app_links(package, fingerprints, statements):
    """Compare intent filters with a deployed asset links document and project identifier."""
    if isinstance(statements, dict):
        from .route_source import links
        return links(package, fingerprints, statements)
    return [s["target"]["package_name"] for s in statements if s["target"].get("package_name")==package and
            set(fingerprints)&set(s["target"].get("sha256_cert_fingerprints",[])) and
            "delegate_permission/common.handle_all_urls" in s.get("relation",[])]


def universal_links(app, details, path):
    """Check for path coverage of associated domains and a deployed AASA file."""
    for item in details:
        if item["appID"]==app:
            for p in item["paths"]:
                if fnmatchcase(path,p.removeprefix("NOT ")):
                    return "excluded" if p.startswith("NOT ") else "allowed"
    return "missing"


def reloads(requests):
    """Test direct calls and subdirectories against a local test server with appropriate fallback."""
    return [r["path"] for r in requests if (r["html"] or r["status"]!=404 if "." in urlsplit(r["path"]).path.split("/")[-1] else not r["html"] or r["status"]!=200)]


def restore(stack, available, requiresLogin, signedIn):
    """Compare saved route status with current registration and available data."""
    return next((r for r in reversed(stack) if r in available and (signedIn or r not in requiresLogin)),"login")


def coverage(commit, routes, targets, runs):
    """Bringing routes, tested entries and open platforms together per commit."""
    return [[r,t] for r in routes for t in targets if [commit,r,t] not in runs]


TOOLS = {
    231: (435, "Routes from go_router erfassen", routes, "{\"nodes\":[{\"path\":\"/\",\"children\":[{\"path\":\"a\"},{\"path\":\"b\",\"navigator\":\"overlay\"}]}]}"),
    232: (436, "Recognizing Ambiguous Routes", ambiguity, "{\"paths\":[\"/orders/:id\",\"/orders/new\",\"/home\"]}"),
    233: (437, "Test path parameters typed", parameters, "{\"pattern\":\"/o/:id/:name\",\"url\":\"/o/9/A%20B\",\"integers\":[\"id\"]}"),
    234: (438, "Check for loop forwarding", redirect, "{\"start\":\"login\",\"links\":{\"login\":\"home\",\"home\":\"login\"}}"),
    235: (439, "Test back navigation per platform", back, "{\"stack\":[\"home\",\"detail\",\"dialog\"],\"actual\":[\"detail\",\"home\"]}"),
    236: (440, "Android App Locally Match Links", app_links, "{\"package\":\"de.app\",\"fingerprints\":[\"AA\"],\"statements\":[{\"target\":{\"package_name\":\"de.demo\",\"sha256_cert_fingerprints\":[\"AA\"]}}]}"),
    237: (441, "iOS Universal Links Locally Match", universal_links, "{\"app\":\"TEAM.id\",\"details\":[{\"appID\":\"TEAM.id\",\"paths\":[\"NOT /admin/*\",\"/*\"]}],\"path\":\"/admin/x\"}"),
    238: (442, "Check web routes after a reload", reloads, "{\"requests\":[{\"path\":\"/a\",\"status\":200,\"html\":true},{\"path\":\"/404.js\",\"status\":200,\"html\":true}]}"),
    239: (443, "Restoring navigation after process restart", restore, "{\"stack\":[\"home\",\"deleted\"],\"available\":[\"home\"],\"requiresLogin\":[\"home\"],\"signedIn\":true}"),
    240: (444, "Issuing cross-platform route suite", coverage, "{\"commit\":\"a\",\"routes\":[\"/\"],\"targets\":[\"web\",\"android\"],\"runs\":[[\"a\",\"/\",\"android\"]]}"),
}
