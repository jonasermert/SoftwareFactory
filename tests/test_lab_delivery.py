import unittest
import shutil
import hashlib
import json
import subprocess
import tempfile
from pathlib import Path
import zipfile

from scripts.extensions.lab.delivery import prepare


@unittest.skipUnless(shutil.which("openssl"),"OpenSSL 3")
class Delivery(unittest.TestCase):
    def test_signed_handoff(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            def openssl(*args):
                return subprocess.check_output(["openssl",*args],cwd=d,stderr=subprocess.PIPE)
            if not openssl("version").startswith(b"OpenSSL 3"):
                self.skipTest("OpenSSL 3")
            openssl("genpkey","-algorithm","ED25519","-out","key")
            public = openssl("pkey","-in","key","-pubout","-outform","DER")[-32:]
            (root/"trusted").write_text(json.dumps({"qa":public.hex()}))
            data = root/"app.apk"
            data.write_bytes(b"sample")
            spec = dict(commit="a"*40,signer="qa",instructions="Install",expires="2099-01-01",
                        files=[dict(path="app.apk",sha256=hashlib.sha256(b"sample").hexdigest(),
                                    store="test",locale="de")])
            def sign():
                (root/"manifest").write_text(json.dumps(spec))
                openssl("pkeyutl","-sign","-inkey","key","-rawin","-in","manifest","-out","sig")
            def run():
                return prepare(root,root/"manifest",root/"sig",root/"trusted","qa","a"*40,root/"out.zip")
            sign()
            data.write_bytes(b"changed")
            self.assertRaises(ValueError,run)
            self.assertFalse((root/"out.zip").exists())
            data.write_bytes(b"sample")
            (root/"manifest").write_text("{}")
            self.assertRaises(ValueError,run)
            spec["expires"]="2020-01-01"
            sign()
            self.assertRaises(ValueError,run)
            spec["expires"]="2099-01-01"
            sign()
            self.assertEqual(run()["count"],1)
            with zipfile.ZipFile(root/"out.zip") as z:
                self.assertEqual(z.read("test/de/app.apk"),b"sample")
            self.assertRaises(FileExistsError,run)
