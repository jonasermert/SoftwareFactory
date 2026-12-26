"""iOS and macOS · 341–350."""
import subprocess
import json
import plistlib
from pathlib import Path, PurePosixPath


def mac_inventory():
    import sys
    if sys.platform != "darwin":
        return dict(available=[], requires="macOS with Xcode")
    def read(*cmd):
        return subprocess.check_output(cmd, timeout=30, text=True).strip()
    return mac(read('xcode-select','-p'), read('xcodebuild','-showsdks').splitlines(),
               json.loads(read('xcrun','simctl','list','devices','available','-j'))['devices'])


def xcarchive(root):
    with (Path(root)/'Info.plist').open('rb') as f:
        info = plistlib.load(f)
    products = Path(root) / "Products"
    targets = []
    for path in sorted(products.rglob("*")):
        if path.suffix not in (".app", ".appex") or path.is_symlink():
            continue
        plist = path / "Info.plist"
        if not plist.is_file():
            plist = path / "Contents" / "Info.plist"
        version = None
        if plist.is_file() and not plist.is_symlink() and plist.resolve().is_relative_to(products.resolve()):
            with plist.open("rb") as stream:
                version = plistlib.load(stream).get("CFBundleVersion")
        targets.append({"name": path.name, "version": version})
    return archive(info, targets)

TITLE = "iOS and macOS"


def workspace(paths, targets):
    """Listing Workspaces, Targets and Shared Schemes of a Flutter Project."""
    paths = [p.replace(chr(92), "/") for p in paths]
    schemes = [PurePosixPath(p) for p in paths if p.endswith(".xcscheme")]
    result = dict(workspaces=[p for p in paths if p.endswith(".xcworkspace")],
                  schemes=[s.stem for s in schemes if "xcshareddata" in s.parts],
                  targets=sorted(set(targets)))
    local = [s.stem for s in schemes if "xcshareddata" not in s.parts]
    if local:
        result["localSchemes"] = local
    return result


def mac(developer, sdks, devices):
    """Retrieve Xcode Selection, SDKs and Available Simulators on Mac."""
    if not developer:
        return dict(available=[], requires="macOS with Xcode")
    return dict(developer=developer,sdks=[s.split('-sdk ')[-1] for s in sdks if '-sdk ' in s],available=[[os,d['name']] for os,items in devices.items() for d in items if d.get('isAvailable') is True])


def pods(lock, plugins):
    """Podfile.lock and the blocked plugin versions of a candidate."""
    import re
    found = dict(re.findall(r'^  - ([^ (]+) [(]([^()]+)[)]',lock,re.M))
    return {p:found.get(p) for p,v in plugins.items() if found.get(p)!=v}


def packages(pins, targets):
    """Package.resolved and capture product references used per target."""
    index = {p['identity']:p['state'].get('revision') for p in pins}
    return {k:{p:index.get(p) for p in v} for k,v in targets.items()}


def privacy(variants, keys, plist):
    """Compare Capabilities and Required Explanatory Texts by Variant."""
    return {v:[cap for cap in caps if not plist.get(v,{}).get(keys[cap],'').strip()] for v,caps in variants.items()}


def sim_plan(device, runtime, tests):
    """Create a temporary simulator for selected tests and remove it in an orderly manner."""
    return dict(create=[device,runtime],run=tests,cleanup=['shutdown created UDID','delete created UDID']) if tests else {}


def archive(info, targets):
    """Evaluate metadata and contained targets of a local archive."""
    props = info['ApplicationProperties']
    result = dict(targets=targets,metadata={k:props[k] for k in ('CFBundleIdentifier','CFBundleVersion','CFBundleShortVersionString') if k in props})
    if targets and isinstance(targets[0], dict):
        result["targets"] = [t["name"] for t in targets]
        result["versionIssues"] = [t["name"] for t in targets if not t.get("version")
                                   or t["version"] != props.get("CFBundleVersion")]
    return result


def sandbox(entitlements, observed):
    """Test file selection and access to shared test folders under the intended entitlements."""
    rw = entitlements.get('com.apple.security.files.user-selected.read-write') is True
    expected = dict(read=rw or entitlements.get('com.apple.security.files.user-selected.read-only') is True,write=rw)
    return [k for k,v in expected.items() if observed.get(k) is not v]


def public_info(metadata):
    """Only collect public verification information of a signed build."""
    return {k:v for k,v in metadata.items() if k in ('identifier','team','timestamp','fingerprint','algorithm') and isinstance(v,str) and len(v)<=128 and v.isprintable() and 'PRIVATE KEY' not in v and '<plist' not in v}


def apple_matrix(build, runs):
    """Simulator-, iPhone-, iPad- and macOS-Connecting evidence based on the buildstand."""
    return [k for k in ('simulator','iPhone','iPad','macOS') if not build or runs.get(k)!=build]


TOOLS = {
    341: (554, "Capture Xcode Project and Schemes", workspace, "{\"paths\":[\"App.xcworkspace\",\"xcshareddata/xcschemes/QA.xcscheme\"],\"targets\":[\"Runner\"]}"),
    342: (557, "Pre-checking Apple tool chain", mac, "{\"developer\":\"Xcode\",\"sdks\":[\"iOS -sdk iphoneos18\"],\"devices\":{\"ios\":[{\"name\":\"Phone\",\"isAvailable\":true}]}}"),
    343: (560, "Reconciling CocoaPods Dependencies", pods, "{\"lock\":\"PODS:\\n  - Foo (1.0):\\n\",\"plugins\":{\"Foo\":\"1.1\"}}"),
    344: (562, "Recognize Swift packages in build", packages, "{\"pins\":[{\"identity\":\"core\",\"state\":{\"revision\":\"abc\"}}],\"targets\":{\"Runner\":[\"core\",\"missing\"]}}"),
    345: (563, "Compare Entitlements and Use Notices", privacy, "{\"variants\":{\"qa\":[\"camera\"]},\"keys\":{\"camera\":\"NSCameraUsageDescription\"},\"plist\":{\"qa\":{}}}"),
    346: (566, "Managing simulator runs in isolation", sim_plan, "{\"device\":\"iPhone\",\"runtime\":\"iOS\",\"tests\":[\"login\"]}"),
    347: (567, "iOS-Checking archives without publication", archive, "{\"info\":{\"ApplicationProperties\":{\"CFBundleVersion\":\"12\",\"SigningIdentity\":\"private\"}},\"targets\":[\"App.app\"]}"),
    348: (570, "macOS-Check sandbox in test profile", sandbox, "{\"entitlements\":{\"com.apple.security.files.user-selected.read-only\":true},\"observed\":{\"read\":true,\"write\":true}}"),
    349: (571, "Prove Apple Signature Status Locally", public_info, "{\"metadata\":{\"identifier\":\"app\",\"token\":\"hidden\"}}"),
    350: (575, "Package Apple acceptance per type of device", apple_matrix, "{\"build\":\"12\",\"runs\":{\"iPhone\":\"12\",\"iPad\":\"11\"}}"),
}
