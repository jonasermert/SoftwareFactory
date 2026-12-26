import io
import os
import time
import unittest

import test_project_terminal as fixture
from scripts.terminal_output import MASK, LIMIT, filtered_lines, redact


class Filtering(unittest.TestCase):
    def test_formats(self):
        for value in ('Authorization: Bearer abcdef', 'GITHUB_TOKEN=secret', '"password": "two words"',
                      'https://user:pass@host', 'ghp_0123456789abc', 'API_KEY=x',
                      'authorization\x1b[0m: secret'):
            self.assertEqual(redact(value),MASK)
        self.assertEqual(redact("2 tests passed"),"2 tests passed")

    def test_boundary_and_oversize(self):
        data = b"x"*4089 + b"password=secret\n" + b"x"*(LIMIT+1) + b"\n"
        data += b"-----BEGIN PRIVATE KEY-----\nprivate\n-----END PRIVATE KEY-----\n"
        data += "Grüße".encode()
        self.assertEqual("".join(filtered_lines(io.BytesIO(data))), (MASK+"\n")*5+"Grüße")


@unittest.skipIf(os.name=="nt","POSIX fixture")
class ProcessPrivacy(unittest.TestCase):
    git,commit,send,request,setUp,wait=(getattr(fixture.TerminalTests,k)
        for k in ("git","commit","send","request","setUp","wait"))

    def test_poll_and_history(self):
        self.binary.write_text("""#!/usr/bin/env python3
import sys,time
print('normal',flush=True)
sys.stderr.write('Authorization: Bearer hidden')
sys.stderr.flush()
time.sleep(.4)
print('value',file=sys.stderr,flush=True)
""")
        item=self.request("start",command="info")
        for _ in range(50):
            item=self.request("poll",id=item["id"])
            self.assertNotIn("hidden",item["output"])
            if "normal" in item["output"]:
                break
            time.sleep(.01)
        final=self.wait(item)
        self.assertEqual(final["output"],"normal\n"+MASK+"\n")
        self.assertNotIn("hidden",str(self.request("list")))
