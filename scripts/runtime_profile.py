"""Local environment fingerprint. Never serialize the working directory."""
from pathlib import Path
import hashlib
import platform
import re
import shutil
import subprocess
from scripts.artifact_proof import tools
from scripts.work_orders import digest


def capture(folder):
    versions=tools()
    git=shutil.which("git")
    if git:
        try:
            result=subprocess.run([git,"--version"],capture_output=True,timeout=3,text=True)
            version=re.match(r"git version ([0-9.]+)",result.stdout)
            if version:
                versions["git"]=version[1]
        except (OSError,subprocess.TimeoutExpired):
            pass
    locks={}
    for filename in ("pubspec.lock","package-lock.json","yarn.lock","pnpm-lock.yaml","poetry.lock"):
        path=folder/filename
        if not path.is_symlink() and path.is_file() and path.stat().st_size<=8000000:
            locks[filename]=hashlib.sha256(path.read_bytes()).hexdigest()
    data=dict(schema="factory.environment.v1",os=platform.system(),arch=platform.machine(),
              tools=versions,locks=locks)
    return dict(data,sha256=digest(data))


def current(c):
    root=c.store.overview.links.links().get(c.key)
    if not root:
        return None
    directory=c.store.projects[c.key].get("directory",".")
    folder=(Path(root)/directory).resolve()
    if not folder.is_relative_to(Path(root).resolve()):
        return None
    return capture(folder)
