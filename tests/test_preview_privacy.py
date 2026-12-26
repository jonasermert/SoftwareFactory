import io
import unittest

from scripts.terminal_output import MASK, filtered_lines, redact


class PreviewPrivacy(unittest.TestCase):
    def test_preview_and_stream_match(self):
        lines = ["visible", "-----BEGIN RSA PRIVATE KEY-----", "example",
                 "-----END RSA PRIVATE KEY-----", "done"]
        expected = "\n".join(["visible", MASK, MASK, MASK, "done"])
        for header in (lines[1], "-----BE\x1b[0mGIN RSA PRIVATE KEY-----"):
            text = "\n".join([lines[0], header, *lines[2:]])
            self.assertEqual(redact(text), expected)
            self.assertEqual("".join(filtered_lines(io.BytesIO(text.encode()))), expected)

    def test_unterminated_header(self):
        for text in ("-----BEGIN PRIVATE KEY-----", "-----BEGIN PRIVATE KEY-----\nbody"):
            self.assertEqual(redact(text), "\n".join([MASK] * len(text.splitlines())))
            self.assertEqual("".join(filtered_lines(io.BytesIO(text.encode()))), redact(text))

