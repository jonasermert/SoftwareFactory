"""Static GoRouter literals and local Android deep link statements."""
import re
from xml.etree import ElementTree

LEX = re.compile(r"""//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[a-zA-Z_]\w*|\S""", re.S)
KINDS = {"GoRoute", "ShellRoute", "StatefulShellRoute", "StatefulShellBranch", "GoRouter"}


def read(source):
    tokens = [s for s in LEX.findall(source) if not s.startswith(("//", "/*"))]
    pairs = {}
    stack = []
    for i, t in enumerate(tokens):
        if t in ("(", "[", "{"):
            stack.append(i)
            if len(stack) > 80:
                raise ValueError("nesting")
        elif t in (")", "]", "}"):
            if not stack or tokens[stack[-1]] != {")":"(", "]":"[", "}":"{"}[t]:
                raise ValueError("unbalanced")
            pairs[stack.pop()] = i
    if stack:
        raise ValueError("unbalanced")

    def walk(start, end):
        result = []
        i = start
        while i < end:
            kind = tokens[i]
            i += 1
            if kind not in KINDS:
                continue
            if tokens[i:i+2] == [".", "indexedStack"]:
                i += 2
            if i >= end or tokens[i] != "(":
                continue
            stop = pairs[i]
            i += 1
            node = {}
            while i < stop:
                key = tokens[i]
                if key in ("path", "name", "navigatorKey", "parentNavigatorKey", "routes", "branches") and tokens[i+1] == ":":
                    i += 2
                    if key in ("routes", "branches"):
                        if tokens[i] == "const":
                            i += 1
                        if tokens[i] == "<":
                            i = tokens.index(">", i, stop) + 1
                        if tokens[i] != "[":
                            raise ValueError("literal list required")
                        children = walk(i+1, pairs[i])
                        if not children and pairs[i] > i+1:
                            raise ValueError("dynamic routes")
                        node["children" if key == "routes" else key] = children
                    else:
                        value = tokens[i]
                        if tokens[i+1] not in (",", ")"):
                            raise ValueError("expression")
                        if key in ("path", "name"):
                            if value[0] not in ("'", '"') or "$" in value or "\\" in value:
                                raise ValueError("literal required")
                            node[key] = value[1:-1]
                        else:
                            if not value.isidentifier():
                                raise ValueError("simple key required")
                            node["navigator"] = value
                i = pairs.get(i, i) + 1
            if kind == "GoRoute" and "path" not in node:
                raise ValueError("missing path")
            if kind == "GoRouter" and "navigator" not in node:
                result.extend(node.get("children", []))
            else:
                result.append(node)
            i = stop+1
        return result

    result = walk(0, len(tokens))
    if not result:
        raise ValueError("no static routes")
    return result


def links(package, fingerprints, data):
    xml = data["manifest"]
    if "<!DOCTYPE" in xml.upper() or not package or not fingerprints:
        raise ValueError("manifest")
    try:
        root = ElementTree.fromstring(xml)
    except ElementTree.ParseError as exc:
        raise ValueError("xml") from exc
    attr = "{http://schemas.android.com/apk/res/android}"
    hosts = set()
    for intent in root.findall(".//intent-filter"):
        actions = {a.get(attr+"name") for a in intent.findall("action")}
        cats = {a.get(attr+"name") for a in intent.findall("category")}
        if "android.intent.action.VIEW" not in actions or not {
            "android.intent.category.BROWSABLE", "android.intent.category.DEFAULT"} <= cats:
            continue
        tags = intent.findall("data")
        if any(tag.get(attr+"scheme") in ("https", "http") for tag in tags):
            hosts.update(tag.get(attr+"host") for tag in tags if tag.get(attr+"host"))
    if not hosts:
        raise ValueError("no web intent")
    result = []
    for host in sorted(hosts):
        targets = [row["target"] for row in data["domains"].get(host, [])
                   if "delegate_permission/common.handle_all_urls" in row.get("relation", [])
                   and row["target"].get("namespace") == "android_app"]
        matching = [t for t in targets if t.get("package_name") == package]
        found = any(set(fingerprints).intersection(t.get("sha256_cert_fingerprints", [])) for t in matching)
        reason = "matched" if found else "fingerprint" if matching else "package" if targets else "document"
        result.append(dict(host=host, status=reason, packages=sorted({t["package_name"] for t in targets})))
    return result
