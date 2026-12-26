"""Read-only simulation for a verified order. Never inspect the checkout."""
import re
import shutil
import sys

import yaml

from scripts.policy import ROOT
from scripts.quality import profile_plan


def simulate(doc, profile, profile_hash):
    blueprint = yaml.safe_load((ROOT / "factory/factory.yaml").read_text(encoding="utf-8"))["blueprint"]
    stages = blueprint["stages"]
    key, kind = doc["project"], profile["type"]
    scope = doc["scope"].lower()
    intent = "\n".join(doc[k].lower() for k in ("title", "goal", "scope", "criteria"))
    limits = doc["limits"].lower()
    tests = doc["tests"].lower()
    workers, checks, conflicts, sdks = [], [], [], []

    def step(stage, reason):
        workers.append(dict(name=stages[stage]["worker"], reason=reason))

    def check(name, reason):
        checks.append(dict(name=name, reason=reason))

    docs = re.search(r"\.mdx?\b|\b(markdown|doku|dokumentation|documentation|readme)\b", scope)
    paths = re.sub(r"\S+\.mdx?\b", "", scope)
    code = re.search(r"\.(dart|py|tsx?|jsx?|yaml|json|rules|sh|kt)\b|\b(quellcode|code|implementierung|backend|frontend|widget|api|logik)\b", paths)
    only = re.search(r"\b(nur|ausschließlich|only) (die )?(doku\w*|markdown|readme)|docs?-only|(?:markdown|documentation|readme) only", scope + "\n" + limits)
    sensitive = re.search(r"\b(auth\w*|login|zugriffsrechte|data access|privacy|datenschutz|sensitive operations|anmeldung|identity|identität|passw\w*|permissions?|berechtigung\w*|rollen?|zugriff\w*|datenzugriff\w*|security|sicherheit\w*|secrets?|tokens?|abhängigkei\w*|dependenc\w*|pubspec|package-lock|firestore|oauth\w*|verschlüsselung|signierung|credentials?)\b", intent)
    writing = bool(docs and (only or not code))
    if only and (code or not docs or re.search(r"\.(dart|py|tsx?|jsx?|yaml|json|rules)\b", doc["goal"].lower())):
        conflicts.append("Only documentation required. Reconcile scope and code changes.")
    if writing and re.search(r"\b(flutter|dart) (test|analyze|pub|format)\b", tests):
        conflicts.append("Documentation route without SDK test contradicts the required SDK tests.")
    if re.search(r"\b(keine? tests?|ohne tests?|no tests?|skip tests?)\b", limits + "\n" + tests):
        conflicts.append("Test waiver contradicts the necessary tests.")
    if sensitive and not writing and re.search(r"keine sicherheitsprüfung|skip security|ohne security", limits):
        conflicts.append("Security testing required for sensitive changes.")
    if re.search(r"\b(veröffentlichen|publish|release durchführen)\b", intent) and re.search(
            r"keine veröffentlichung|no release|do not publish|no publication|or publish releases|nicht veröffentlichen", limits + "\n" + profile["scope"].lower()):
        conflicts.append("Compare publication with project boundaries.")

    step(blueprint["start"]["to"], "Checking repository and order limits.")
    for stage, pattern, reason in [
        ("research", r"technisch unklar|machbarkeit|technical uncertainty", "Clarifying technical uncertainty."),
        ("product", r"produktverhalten unklar|ambiguous behavior", "Clarifying product behaviour."),
        ("architecture", r"architektur|architecture|public api|öffentliche api", "Architecture or public API affected."),
        ("ux", r"\b(ui|ux|widget|layout|screen|oberfläche|design)\b", "Check the change of surface."),
        ("backend", r"\b(backend|datenbank|datenmodell|servicevertrag|database|api)\b", "Checking data or service contract."),
    ]:
        if not writing and re.search(pattern, intent):
            step(stage, reason)
    step("spec", "Record acceptance criteria and wait for human release.")
    sdk = kind.split("-")[0]
    route = "write-docs" if writing else ("implement" if sdk == "warp" else "implement-" + sdk)
    if route not in {edge["stage"] for edge in stages["spec"]["to"]}:
        raise ValueError("Route missing in the blueprint")
    step(route, "Scope of documentation limited." if writing else f"Code in profile {kind}.")
    if docs:
        check("Markdown and Links", "Modified paths, internal references and scope check.")
    if not writing:
        step("quality", "Test results tested for acceptance criteria.")
        for cwd, args in profile_plan(key, profile):
            command = ["python", *args[1:]] if args[0] == sys.executable else args
            if command[0] in ("flutter", "dart") and command[0] not in sdks:
                sdks.append(command[0])
            reason = {"--version": "SDK-Version feststellen.", "pub": "Dissolve dependencies.",
                      "format": "Check format without changes.", "analyze": "Perform static analysis.",
                      "test": "Checking regressions in the project.", "-m": "Checking factory configuration and behavior."}
            check(f"{cwd} · {' '.join(command)}", reason[command[1]])
        if sdk == "dart" and re.search(r"\bflutter\b", scope + "\n" + tests):
            conflicts.append("Flutter Requirement Does Not Fit with Pure Dart Profile.")
        if sensitive:
            step("security", f"Safety related change ({sensitive[0]}) Testing for successful QA.")
            check("Safety assessment", "Check permissions, trust limits and negative tests on the same commit.")
    step("review", "Compare evidence and scope with the released specification.")
    plan = dict(schema="softwarefactory.order-plan.v1", approved=False,
                order={k: doc[k] for k in ("taskId", "taskRevision", "version", "sha256", "commit")},
                profile=dict(key=key, type=kind, sha256=profile_hash), workers=workers, checks=checks,
                requestedTests=doc["tests"], conflicts=conflicts, requiredSdks=sdks)
    return dict(plan=plan, missingSdks=[sdk for sdk in sdks if not shutil.which(sdk)])
