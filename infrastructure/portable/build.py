"""Build the portable zipapp from a compiled Flutter web dashboard."""
from importlib.metadata import distribution
from pathlib import Path
import sys
from zipfile import ZipFile, ZIP_DEFLATED

root = Path(__file__).resolve().parents[2]
web = root / "apps/factory_dashboard/build/web"
yaml = distribution("PyYAML")
if yaml.version != "6.0.3" or not all((web / name).is_file() for name in
                                     ("index.html", "main.dart.js", "favicon.png", "assets/NOTICES")):
    sys.exit("PyYAML 6.0.3 and complete Flutter web build required")
with ZipFile(sys.argv[1], "w", ZIP_DEFLATED, compresslevel=6) as app:
    app.write(Path(__file__).with_name("start.py"), "__main__.py")
    app.writestr("scripts/__init__.py", "")
    for name in "access analytics campaign dashboard diagnostics desktop_checks desktop_checkouts github_api monitoring project_overview github_view history pilot policy projects release repairs retrieval tasks".split():
        app.write(root / f"scripts/{name}.py", f"scripts/{name}.py")
    for pattern in ("config/projects.yaml", "factory/factory.yaml", "factory/workers/*/worker.md",
                    "campaigns/regression-pilot.yaml", "LICENSE", "THIRD_PARTY_NOTICES.md",
                    "VERSION"):
        for path in root.glob(pattern):
            app.write(path, path.relative_to(root))
    for path in web.rglob("*"):
        if path.is_file() and path.suffix != ".map":
            app.write(path, path.relative_to(root))
    for path in yaml.files:
        if str(path).startswith("yaml/") and path.suffix == ".py":
            app.write(yaml.locate_file(path), str(path))
        elif str(path).endswith("/licenses/LICENSE"):
            app.write(yaml.locate_file(path), "PyYAML-LICENSE")
