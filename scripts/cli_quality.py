"""Read local project metadata. Running a toolchain needs a trusted checkout."""
import os
import re

READ = ("status --format json", "deps list", "deps diagnose --dry-run",
        "workspace list --format json", "workspace check --changed --dry-run",
        "check --dry-run")
RUN = ("check", "check --profile strict", "workspace check --changed",
       "flutter check", "dart check", "deps get --offline")


def commands(project):
    yield from READ
    if project and project in os.getenv("FACTORY_CLI_TRUSTED","").split(","):
        yield from RUN


def allowed(args,project):
    if " ".join(args) in commands(project):
        return True
    return (len(args)==3 and args[:2]==["deps","why"] and
            bool(re.fullmatch(r"[a-z][a-z0-9_]{0,62}",args[2])))
