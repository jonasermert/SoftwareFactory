"""Hold incomplete records outside of the session buffer until they can be classified."""
import re

LIMIT = 65536
MASK = "[redacted]"
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
SENSITIVE = re.compile(
    r"""(?ix)
    (?:authorization|proxy-authorization|cookie|set-cookie|password|passwd|passwort|
       api[_-]?key|token|secret|private[_-]?key)["']?\s*[:=]
    | \b(?:bearer|basic)\s+[a-z0-9._+/=-]{5,}
    | (?:github_pat_|gh[pousr]_|glpat-|sk-)[a-z0-9_-]{8,}
    | \beyJ[\w-]+\.[\w-]+\.[\w-]+
    | ://[^/\s:@]+:[^/\s@]+@
    """
)


def _line(text, inside):
    clean = ANSI.sub("", text)
    start = "-----BEGIN " in clean and "PRIVATE KEY-----" in clean
    end = "-----END " in clean and "PRIVATE KEY-----" in clean
    hidden = inside or start or end or SENSITIVE.search(clean)
    return (MASK if hidden else clean), (inside or start) and not end


def redact(text):
    rows = []
    inside = False
    for line in text.split("\n"):
        row, inside = _line(line, inside)
        rows.append(row)
    return "\n".join(rows)


def filtered_lines(pipe):
    # Decode after framing so a UTF-8 character or secret may span arbitrary reads.
    pending = bytearray()
    discard = False
    private_key = False
    for block in iter(lambda: pipe.read(4096), b""):
        parts = block.split(b"\n")
        for index, chunk in enumerate(parts):
            if not discard:
                pending.extend(chunk)
                if len(pending)>LIMIT:
                    pending.clear()
                    discard=True
            if index==len(parts)-1:
                break
            line = pending.decode("utf-8","replace")
            row, private_key = _line(line, private_key)
            yield (MASK if discard else row) + "\n"
            pending.clear()
            discard = False
    if pending or discard:
        yield MASK if discard else _line(pending.decode("utf-8", "replace"), private_key)[0]

