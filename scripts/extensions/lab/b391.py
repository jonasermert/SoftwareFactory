"""Supply chain and project protection · 391–400."""
import json
import hashlib
import re
import subprocess
import tempfile
import shutil
from pathlib import Path


def canonical(obj):
    return json.dumps(obj,sort_keys=True,separators=(',',':'),allow_nan=False)


def inspect_tool(path, version, source):
    file = Path(path).resolve(strict=True)
    with file.open('rb') as stream:
        return [str(file),version,source,hashlib.file_digest(stream,'sha256').hexdigest()]

TITLE = "Supply chain and project protection"


def tools(items):
    """Capture local SDK and generator paths with version, source and checksum."""
    invalid = []
    for row in items:
        path, version, source, digest = row[:4]
        if (len(row) not in (4, 5) or not all((path,version,source))
                or not re.fullmatch("[a-f0-9]{64}",digest)
                or len(row) == 5 and row[4] != digest):
            invalid.append(path)
    return invalid


def freeze(locks, tools):
    """Export locked package versions and tool states as an immutable input list."""
    if not locks or not tools:
        return dict(payload=None, sha256=None, missing=[k for k,v in
                    (("locks",locks), ("tools",tools)) if not v])
    payload = canonical(dict(locks=locks,tools=tools))
    return dict(payload=payload,sha256=hashlib.sha256(payload.encode()).hexdigest())


def components(dart, native):
    """Bringing together dart packages and well-known native libraries into one machine-readable inventory."""
    return [dict(name=k,version=v,ecosystem=e) for e,packages in [('dart',dart),('native',native)] for k,v in sorted(packages.items())]


def advisories(platform, versions, alerts):
    """Filter existing security messages by actual version and platform."""
    found = []
    for key, name, affected, targets in alerts:
        version = versions.get(name)
        if isinstance(version, dict):
            if version.get("shipped") is not True:
                continue
            version = version["version"]
        if version is not None and version in affected and platform in targets:
            found.append(key)
    return found


def exclude(files):
    """Report unwanted file types and known local configuration names before exporting."""
    return [p for p in files if p.lower().replace('\\','/').split('/')[-1].startswith('.env') or p.lower().endswith(('.pem','.key','.jks','.p12','.keystore','local.properties','key.properties','google-services.json','googleservice-info.plist'))]


def redact(data):
    """Remove personal paths and sensitive fields with a verifiable preview."""
    def mask(v):
        if isinstance(v,dict):
            return {k:'[redacted]' if re.search('token|secret|password|authorization|cookie|email|api.?key',k,re.I) else mask(x) for k,x in v.items()}
        if isinstance(v,list):
            return [mask(x) for x in v]
        if isinstance(v,str):
            v = re.sub(r"[\w.+%-]+@[\w.-]+\.[a-zA-Z]{2,}", "[redacted]", v)
            return re.sub(r'(?:/Users/|/home/|[A-Za-z]:[\\/]Users[\\/])[^\\/\s]+','~',v,flags=re.I)
        return v
    return mask(data)


def statement(commit, tools, inputs, artifacts):
    """Link Source Commit, Tools, Inputs and Artifact Digests in a Signable Statement."""
    if not artifacts or not all(re.fullmatch('[a-f0-9]{64}',v) for v in artifacts.values()):
        raise ValueError('digest')
    return canonical({'_type':'https://in-toto.io/Statement/v1','subject':[{'name':k,'digest':{'sha256':v}} for k,v in sorted(artifacts.items())],'predicateType':'urn:softwarefactory:build:v1','predicate':dict(commit=commit,tools=tools,inputs=inputs)})


def verify(identity, trusted, message_hex, signature):
    """Explicitly deposited public keys to check signature and expected identity."""
    if identity not in trusted:
        return "unknown_identity"
    key = bytes.fromhex(trusted[identity])
    sig = bytes.fromhex(signature)
    if len(key)!=32 or len(sig)!=64:
        return 'invalid'
    if not shutil.which('openssl'):
        return 'unavailable'
    try:
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)
            (path/'key').write_bytes(bytes.fromhex('302a300506032b6570032100')+key)
            (path/'sig').write_bytes(sig)
            (path/'msg').write_bytes(bytes.fromhex(message_hex))
            result = subprocess.run(['openssl','pkeyutl','-verify','-pubin','-inkey','key','-keyform','DER','-rawin','-in','msg','-sigfile','sig'],cwd=d,timeout=5,capture_output=True)
            return 'match' if result.returncode==0 else 'invalid'
    except (OSError,subprocess.TimeoutExpired):
        return 'unavailable'


def compare(left, right, files1, files2, variable):
    """Compare file contents and known variable metadata from two builds of the same commit."""
    if not left or left!=right:
        raise ValueError('commit')
    diff = sorted(p for p in set(files1)|set(files2) if p not in files1 or p not in files2 or files1[p]!=files2[p])
    return dict(content=[p for p in diff if p not in variable],metadata=[p for p in diff if p in variable])


def review(expected, verified, questions):
    """Present open origin questions and verified artifacts per candidate in a decision template."""
    if not expected:
        return dict(questions=list(questions)+["missing artifacts"],unconfirmed=[],decision=None)
    return dict(questions=questions,unconfirmed=[p for p,h in expected.items() if not h or verified.get(p)!=h],decision=None)


TOOLS = {
    391: (658, "Documenting tool origin", tools, "{\"items\":[[\"sdk\",\"1\",\"local\",\"bad\"]]}"),
    392: (662, "Determine build dependencies", freeze, "{\"locks\":{\"a\":\"1\"},\"tools\":{\"dart\":\"3\"}}"),
    393: (661, "Create a list of components for Flutter builds", components, "{\"dart\":{\"core\":\"1\"},\"native\":{\"sqlite\":\"3\"}}"),
    394: (665, "Assign dependency alerts to a build", advisories, "{\"platform\":\"ios\",\"versions\":{\"a\":\"1\"},\"alerts\":[[\"A\",\"a\",[\"1\"],[\"ios\"]],[\"B\",\"a\",[\"2\"],[\"ios\"]]]}"),
    395: (666, "Preventing Confidential Files in Artifact", exclude, "{\"files\":[\"a/.env.qa\",\"config/local.properties\",\"a.dart\"]}"),
    396: (674, "Designing protocol exports to be data-efficient", redact, "{\"data\":{\"path\":\"/Users/jane/app\",\"auth\":{\"token\":\"secret\"}}}"),
    397: (667, "Create build provenance", statement, "{\"commit\":\"abc\",\"tools\":{\"sdk\":\"3\"},\"inputs\":[\"lock\"],\"artifacts\":{\"app.apk\":\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"}}"),
    398: (669, "Verify Signed Evidence Locally", verify, "{\"identity\":\"test\",\"trusted\":{\"test\":\"3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c\"},\"message_hex\":\"72\",\"signature\":\"92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00\"}"),
    399: (671, "Compare two independent builds", compare, "{\"left\":\"a\",\"right\":\"a\",\"files1\":{\"app\":\"x\",\"date\":\"1\"},\"files2\":{\"app\":\"y\",\"date\":\"2\"},\"variable\":[\"date\"]}"),
    400: (676, "Bundle supply chain review before release", review, "{\"expected\":{\"app\":\"abc\"},\"verified\":{\"app\":\"def\"},\"questions\":[\"source\"]}"),
}
