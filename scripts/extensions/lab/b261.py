"""Internationalisation · 261–270."""
import re
from decimal import Decimal
from datetime import datetime
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

TITLE = "Internationalisation"


def locales(packages):
    """l10n.yaml, Resolve template file and available language variants per package."""
    return {k:v.get("arb-dir","lib/l10n")+"/"+v.get("template-arb-file","app_en.arb") for k,v in packages.items()}


def missing(base, translated, fallback):
    """Show missing and excess entries per language with fallback origin."""
    keys=lambda obj:{k for k in obj if not k.startswith("@")}
    absent=keys(base)-keys(translated)
    return dict(missing=sorted(absent-keys(fallback)),inherited=sorted(absent&keys(fallback)),extra=sorted(keys(translated)-keys(base)))


def placeholders(base, target):
    """Compare ARB metadata and parameters used per message."""
    def params(obj):
        return {f"{k}.{n}":v.get("type") for k,row in obj.items() if k.startswith("@") and isinstance(row,dict)
                for n,v in row.get("placeholders",{}).items()}
    a,b=params(base),params(target)
    return sorted(k for k in set(a)|set(b) if a.get(k)!=b.get(k) or k not in a or k not in b)


def render_plural(message, locale, numbers):
    """Integer cardinal forms for simple German and English Flutter ARB entries."""
    if locale.split("_")[0].split("-")[0] not in ("de", "en"):
        raise ValueError("locale")
    header = re.search(r"\{(\w+)\s*,\s*plural\s*,", message)
    if not header:
        raise ValueError("plural")
    name = header[1]
    branches = {}
    i = header.end()
    while i < len(message):
        i += len(message[i:]) - len(message[i:].lstrip())
        if message[i:i+1] == "}":
            break
        match = re.match(r"(=\d+|zero|one|two|few|many|other)\s*\{", message[i:])
        if not match or match[1] in branches:
            raise ValueError("branch")
        i += match.end()
        start = i
        depth = 1
        while i < len(message) and depth:
            depth += (message[i] == "{") - (message[i] == "}")
            i += 1
        if depth:
            raise ValueError("unclosed")
        branches[match[1]] = message[start:i-1]
    if i == len(message) or "other" not in branches:
        raise ValueError("other")
    out = {}
    for n in numbers:
        if type(n) is not int:
            raise ValueError("integer")
        branch = branches.get(f"={n}", branches.get("one") if abs(n)==1 and "one" in branches else branches["other"])
        out[str(n)] = message[:header.start()] + branch.replace("{"+name+"}",str(n)).replace("#",str(n)) + message[i+1:]
    return out


def plurals(messages):
    """render plural messages with examples of zero, one, multiple and other values."""
    if isinstance(messages.get("entries"),dict) and "locale" in messages:
        locale = messages["locale"]
        result = {}
        for key,value in messages["entries"].items():
            if isinstance(value,str) and not key.startswith("@") and re.search(r",\s*plural\s*,",value):
                try:
                    result[key] = dict(locale=locale, examples=render_plural(value,locale,messages.get("values",[0,1,2,5,100])))
                except ValueError as exc:
                    result[key] = dict(locale=locale, error=str(exc))
        return result
    return [k for k,v in messages.items() if isinstance(v,str) and re.search(r",\s*plural\s*,",v) and not re.search(r"\bother\s*\{",v)]


def literal(source):
    """Collect Visible String Literals in Supported Flutter Widgets and Exclude Technical Keys."""
    return [[i,m[1]] for i,line in enumerate(source.splitlines(),1)
            if (m:=re.search(r"""(?:\bText\(\s*|\b(?:labelText|tooltip):\s*)['"]([^'"]+)['"]""",line))]


def pseudo(arb):
    """Provide a temporary extended language variant while maintaining the placeholders."""
    def stretch(s):
        depth=0
        out=[]
        escaped = False
        for c in s:
            if escaped or c == "\\":
                out.append(c)
                escaped = not escaped
                continue
            if c=="{":
                depth+=1
            out.append(c*2 if c.isalpha() and depth==0 else c)
            if c=="}":
                depth-=1
            if depth<0:
                raise ValueError()
        if depth:
            raise ValueError()
        return "["+"".join(out)+"]"
    return {k:v if k.startswith("@") else stretch(v) for k,v in arb.items()}


def rtl(widgets):
    """Compare direction-sensitive distances, icons and navigation sequences in RTL test cases."""
    return [k for k,side,mirror in widgets if side in ("left","right") and not mirror]


def formats(utc, zone, amount, locale):
    """Running country-specific examples of date, time, decimals and currencies."""
    if zone not in ("Europe/Berlin","UTC","America/New_York"):
        raise ValueError()
    date=datetime.fromisoformat(utc)
    if date.tzinfo is None:
        raise ValueError()
    try:
        clock=date.astimezone(ZoneInfo(zone)).isoformat()
    except ZoneInfoNotFoundError:
        clock=None
    money=f"{Decimal(str(amount)):,.2f}"
    return [clock,money.translate(str.maketrans(",.",".,")) if locale.lower().replace("_","-").split("-")[0]=="de" else money]


def exchange(original, current, delivery):
    """Export only changed keys and their descriptions and check returns before import."""
    if isinstance(delivery.get("translations"),dict) and "baseline" in delivery:
        baseline = delivery["baseline"]
        def entry(source,k):
            return dict(text=source.get(k),metadata=source.get("@"+k,{}))
        changed = {k:entry(current,k) for k in current if not k.startswith("@")
                   and entry(current,k) != entry(baseline,k)}
        accepted, hold = {}, []
        for k,v in delivery["translations"].items():
            if (k not in changed or k not in original or entry(original,k)!=entry(current,k)
                    or not isinstance(v,str) or not v.strip()
                    or set(re.findall(r"\{(\w+)\s*[,}]",v)) != set(re.findall(r"\{(\w+)\s*[,}]",current[k]))):
                hold.append(k)
            else:
                accepted[k] = v
        return dict(export=changed,accepted=accepted,hold=sorted(hold))
    valid={k:v for k,v in delivery.items() if k in original and original[k]==current.get(k)}
    return dict(accepted=valid,hold=sorted(set(delivery)-set(valid)))


def release(locales, proof):
    """Bundle translation status, format checks, layout images and manual assessment."""
    return {k:sorted({"strings","formats","layout","review"}-set(proof.get(k,[]))) for k in locales}


TOOLS = {
    261: (465, "Recognize ARB files and source language", locales, "{\"packages\":{\"app\":{\"arb-dir\":\"lib/l10n\",\"template-arb-file\":\"app_en.arb\"},\"lib\":{\"template-arb-file\":\"strings_de.arb\"}}}"),
    262: (466, "Finding missing translation keys", missing, "{\"base\":{\"a\":\"A\",\"b\":\"B\"},\"translated\":{\"a\":\"A\",\"c\":\"C\"},\"fallback\":{\"b\":\"B\"}}"),
    263: (467, "Compare placeholder types", placeholders, "{\"base\":{\"@count\":{\"placeholders\":{\"n\":{\"type\":\"int\"}}}},\"target\":{\"@count\":{\"placeholders\":{\"n\":{\"type\":\"String\"}}}}}"),
    264: (468, "Testing ICU plural forms", plurals, "{\"messages\":{\"n\":\"{n, plural, one{One}}\",\"m\":\"{n, plural, other{All}}\"}}"),
    265: (469, "Detecting non-localized UI texts", literal, "{\"source\":\"Text('Hello')\\nKey('id')\"}"),
    266: (470, "Creating pseudo-localization", pseudo, "{\"arb\":{\"hi\":\"Hello {user}\",\"@hi\":{}}}"),
    267: (471, "Verify right-to-left layouts", rtl, "{\"widgets\":[[\"back\",\"left\",false],[\"title\",\"start\",true]]}"),
    268: (472, "Check date and number formats", formats, "{\"utc\":\"2024-03-31T01:30:00+00:00\",\"zone\":\"Europe/Berlin\",\"amount\":1234.5,\"locale\":\"de\"}"),
    269: (473, "Exchange translation packages in a controlled manner", exchange, "{\"original\":{\"ok\":\"OK\",\"no\":\"No\"},\"current\":{\"ok\":\"Save\",\"no\":\"No\"},\"delivery\":{\"ok\":\"OK\",\"no\":\"Nein\"}}"),
    270: (474, "Document language release per version", release, "{\"locales\":[\"de\",\"en\"],\"proof\":{\"de\":[\"strings\",\"formats\",\"review\"]}}"),
}
