"""Design system and components · 241–250."""
import re,json

def resolve(tokens):
    result={}
    for name in tokens:
        seen=set()
        x=tokens[name]
        while x.startswith("$"):
            if x in seen:
                raise ValueError("cycle")
            seen.add(x)
            if x[1:] not in tokens:
                raise ValueError("unknown token")
            x=tokens[x[1:]]
        if not re.fullmatch("#[0-9a-fA-F]{6}",x) or not re.fullmatch("[a-z][a-z0-9_]*",name):
            raise ValueError()
        result[name]=x
    return result

TITLE = "Design system and components"


def tokens(colors, spacing):
    """Version colors, distances, radii and fonts with stable names and variants."""
    if sorted(set(spacing))!=spacing or min(spacing)<0:
        raise ValueError()
    return dict(colors=resolve(colors),spacing=spacing)


def theme(colors):
    """Create ColorScheme, TextTheme and Project-Specific ThemeExtensions from Shared Tokens."""
    return "ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Color(0xff"+resolve(colors)["accent"][1:]+")), useMaterial3: true)"


def css(colors):
    """Derive CSS variables for the React dashboard from the same tokens."""
    return "@theme {\n"+"\n".join(f"  --color-{k.replace('_','-')}: {v};" for k,v in resolve(colors).items())+"\n}"


def hardcoded(files, exceptPaths):
    """List hard-coded colors outside allowed theme and brand areas."""
    return [[path,n] for path,s in files.items() if path not in exceptPaths for n,line in enumerate(s.splitlines(),1) if re.search(r"Color\(\s*0x\w{8}",line)]


def gallery(widgets):
    """Open Registered widgets with sample data, variants and references in a local gallery."""
    return {f"{p}/{w}":sorted({v for pkg,name,v in widgets if (pkg,name)==(p,w)}) for p,w,_ in widgets}


def states(components):
    """Make charging, empty, error and success states without a network accessible for data components."""
    return {k:sorted({"empty","loading","loaded","error"}-set(v)) for k,v in components.items()}


def grid(widths, columnWidth, spacing, scale):
    """render components side by side at configured widths and text scaling."""
    if columnWidth <= 0 or scale <= 0 or spacing < 0 or any(w <= 0 for w in widths):
        raise ValueError("invalid geometry")
    return [max(1,int((w+spacing)//(columnWidth*scale+spacing))) for w in widths]


def motion(standard, reduced):
    """Compare State Changes with Deactivated Animations and Normal Movement."""
    return dict(same=standard[-1]==reduced[-1],stepsSaved=len(standard)-len(reduced))


def impact(changed, uses):
    """Track token changes up to affected components and stored reference images."""
    dirty=set(changed)
    while True:
        more={k for k,v in uses.items() if dirty.intersection(v)}-dirty
        if not more:
            return sorted(dirty-set(changed))
        dirty.update(more)


def upgrade(changed, apps):
    """Planning a package upgrade with affected components, migration hints and visual acceptance."""
    result = {}
    for app, config in apps.items():
        if isinstance(config, list):
            affected = sorted(set(changed).intersection(config))
            if affected:
                result[app] = affected
            continue
        uses = config["uses"]
        overrides = config.get("overrides", [])
        if not isinstance(uses, dict) or not isinstance(overrides, list):
            raise ValueError("invalid app configuration")
        widgets = impact(changed, uses)
        local = sorted(set(changed).intersection(overrides))
        if widgets or local:
            result[app] = dict(widgets=widgets, reviewOverrides=local,
                               migration="Reconcile local values" if local else "Updating Tokens",
                               visualReview="open")
    return result


TOOLS = {
    241: (445, "Managing Design Tokens as a Common Source", tokens, "{\"colors\":{\"accent\":\"#ff862e\",\"focus\":\"$accent\"},\"spacing\":[4,8]}"),
    242: (446, "Generating Flutter Themes from Tokens", theme, "{\"colors\":{\"accent\":\"#ff862e\"}}"),
    243: (447, "Synchronize Tailwind themes", css, "{\"colors\":{\"accent\":\"#ff862e\",\"focus\":\"$accent\"}}"),
    244: (448, "Finding different component colors", hardcoded, "{\"files\":{\"lib/a.dart\":\"Color(0xff123456)\",\"lib/theme.dart\":\"Color(0xff123456)\"},\"exceptPaths\":[\"lib/theme.dart\"]}"),
    245: (449, "Build a Component Catalog for Widgets", gallery, "{\"widgets\":[[\"a\",\"Button\",\"dark\"],[\"b\",\"Button\",\"light\"]]}"),
    246: (450, "Checking empty and faulty components", states, "{\"components\":{\"table\":[\"loaded\",\"empty\",\"loading\"]}}"),
    247: (451, "Make responsive component grids visible", grid, "{\"widths\":[320,600],\"columnWidth\":260,\"spacing\":16,\"scale\":1}"),
    248: (452, "Checking animations with reduced movement", motion, "{\"standard\":[\"idle\",\"loading\",\"ready\"],\"reduced\":[\"idle\",\"ready\"]}"),
    249: (453, "Representing design changes as a targeted diff", impact, "{\"changed\":[\"accent\"],\"uses\":{\"button\":[\"accent\"],\"card\":[\"button\"],\"text\":[\"font\"]}}"),
    250: (454, "Prepare design system upgrade per app", upgrade, "{\"changed\":[\"accent\"],\"apps\":{\"app\":[\"accent\"],\"demo\":[]}}"),
}
