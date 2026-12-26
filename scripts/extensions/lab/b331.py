"""Android development · 331–340."""
from pathlib import Path, PurePosixPath
import subprocess
import xml.etree.ElementTree as ET


def checkout(root):
    return inventory([str(p.relative_to(root)) for p in Path(root).rglob('*') if p.is_file()])


def validate_bundle(bundletool, archive):
    jar, bundle = Path(bundletool).resolve(strict=True), Path(archive).resolve(strict=True)
    if jar.suffix != '.jar' or bundle.suffix != '.aab':
        raise ValueError('bundletool.jar and AAB required')
    result = subprocess.run(['java', '-jar', str(jar), 'validate', '--bundle='+str(bundle)],
                            capture_output=True, timeout=60, check=False)
    report=bundle_check(bundle.name,result.returncode)
    if not report["validated"]:
        report["stage"]="bundletool validate"
        report["exitCode"]=result.returncode
        lines=(result.stderr or result.stdout or b"").decode("utf-8","replace").splitlines()
        report["reason"]=next((line.strip()[:300] for line in lines if line.strip()),"Bundle invalid")
    return report


def entries(xml):
    if '<!' in xml.replace('<!--', ''):
        raise ValueError('DTD')
    try:
        tree = ET.fromstring(xml)
    except ET.ParseError as exc:
        raise ValueError('Manifest') from exc
    return {e.tag+':'+e.get('{http://schemas.android.com/apk/res/android}name', '')
            for e in tree.iter() if e.tag in {'uses-permission','activity','service','receiver','provider','activity-alias'}}

TITLE = "Android development"


def inventory(files):
    """Capture modules, buildscripts, version catalog and wrappers from the checkout."""
    files = [p.replace(chr(92), "/") for p in files]
    return dict(modules=sorted({str(PurePosixPath(p).parent) for p in files if PurePosixPath(p).name in ('build.gradle','build.gradle.kts')}), configs=[p for p in files if p.endswith(('.gradle','.gradle.kts','.versions.toml','gradle-wrapper.properties','gradlew','gradlew.bat'))])


def versions(required, installed):
    """Compare installed Java, Gradle, AGP and Kotlin versions with project specifications."""
    return {k:[v,installed.get(k)] for k,v in required.items() if installed.get(k)!=v}


def sdk(platform, tools, installed):
    """List Required Local SDK Components Before an Android Build."""
    required = {"platform-tools", f"platforms;android-{platform}"}
    if isinstance(tools, dict):
        if tools.get("ndk"):
            required.add("ndk;" + tools["ndk"])
        tools = tools["build"]
    required.add("build-tools;" + tools)
    return sorted(required-set(installed))


def manifest(old, newXml):
    """Check merged manifest files for new permissions and components."""
    if isinstance(newXml, dict):
        return {key: sorted(entries(xml) - entries(old)) for key, xml in newXml.items()}
    return sorted(entries(newXml)-entries(old))


def artifact(approved, builds):
    """Assigning released flavage and entry point combinations to an artifact."""
    result = []
    for row in builds:
        flavor, entry, path = row[:3]
        if len(row) not in (3, 4):
            raise ValueError("invalid build")
        item = dict(flavor=flavor, entry=entry, file=path, allowed=[flavor, entry] in approved)
        if len(row) == 4:
            item["applicationId"] = row[3]
        result.append(item)
    return result


def abis(files):
    """Invent native libraries and assets per ABI."""
    out = {}
    expected = files.get("expected") if isinstance(files, dict) else None
    if isinstance(files, dict):
        files = files["paths"]
    for path in files:
        parts = path.replace(chr(92), "/").split('/')
        if 'lib' in parts and path.endswith('.so'):
            out.setdefault(parts[parts.index('lib')+1], []).append(path)
        elif 'assets' in parts:
            out.setdefault('assets', []).append(path)
    if expected is not None:
        missing = {}
        for abi, libraries in expected.items():
            present = {p.replace(chr(92), "/").split("/")[-1] for p in out.get(abi, [])}
            if absent := sorted(set(libraries) - present):
                missing[abi] = absent
        return dict(inventory=out, missing=missing)
    return out


def bundle_check(archive, exit_code):
    """Examine an existing AAB file with locally configured test tool."""
    if isinstance(exit_code,dict):
        result=bundle_check(archive,exit_code["code"])
        if not result["validated"]:
            result.update(stage="bundletool validate",reason=exit_code.get("reason","Testing AAB")[:300])
        return result
    return dict(archive=archive,validated=archive.endswith('.aab') and type(exit_code) is int and exit_code==0)


def upgrade_plan(old, new, approved, synthetic):
    """Install two expressly approved test versions with synthetic data sets one after the other."""
    return [['install',old],['seed','synthetic'],['update',new],['verify','synthetic']] if synthetic is True and old<new and {old,new}<=set(approved) else []


def lifecycle(states):
    """Offer rotation, background change and process restart as a reproducible test sequence."""
    return [[i,s,'verify restored state'] for i,s in enumerate(states,1) if s in ('rotate','background','restart','resume')]


def report(build, proofs):
    """Merge variants, manifest changes, installation sample and checksums."""
    if isinstance(build, dict):
        from re import fullmatch
        fingerprint = build["sha256"]
        if not fullmatch("[0-9a-f]{64}", fingerprint):
            raise ValueError("invalid sha256")
        build = fingerprint
    return [k for k in ('variants','manifest','install','sha256') if not build or proofs.get(k)!=build]


TOOLS = {
    331: (535, "Recognizing Gradle Project Structure", inventory, "{\"files\":[\"app/build.gradle.kts\",\"gradle/libs.versions.toml\"]}"),
    332: (536, "Matching Android tool chain", versions, "{\"required\":{\"java\":\"17\",\"agp\":\"8\"},\"installed\":{\"java\":\"17\"}}"),
    333: (537, "Pre-check of SDK platforms and NDK", sdk, "{\"platform\":35,\"tools\":\"35.0.0\",\"installed\":[\"platform-tools\"]}"),
    334: (539, "Compare manifest per build variant", manifest, "{\"old\":\"<manifest/>\",\"newXml\":\"<manifest xmlns:android=\\\"http://schemas.android.com/apk/res/android\\\"><uses-permission android:name=\\\"CAMERA\\\"/></manifest>\"}"),
    335: (541, "Build Android Flavors Targeted", artifact, "{\"approved\":[[\"qa\",\"qa.dart\"]],\"builds\":[[\"qa\",\"qa.dart\",\"qa.apk\"],[\"prod\",\"main.dart\",\"prod.apk\"]]}"),
    336: (545, "Checking APK content by architecture", abis, "{\"files\":[\"base/lib/arm64-v8a/libapp.so\",\"assets/a\"]}"),
    337: (542, "App bundle local validate", bundle_check, "{\"archive\":\"demo.aab\",\"exit_code\":1}"),
    338: (544, "Try upgrading to isolated Android device", upgrade_plan, "{\"old\":5,\"new\":6,\"approved\":[5,6],\"synthetic\":true}"),
    339: (549, "Test Android lifecycle under load", lifecycle, "{\"states\":[\"rotate\",\"background\",\"restart\"]}"),
    340: (548, "Create Android acceptance package", report, "{\"build\":\"a\",\"proofs\":{\"manifest\":\"b\",\"install\":\"a\"}}"),
}
