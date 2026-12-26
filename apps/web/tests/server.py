"""Isolated test profile. Run from the repository root."""
import os
import sys
from threading import Thread
from pathlib import Path
from tempfile import TemporaryDirectory

for name in list(os.environ):
    if name.startswith("FACTORY_"):
        del os.environ[name]

from scripts.dashboard import Store, handler, WEB, ThreadingHTTPServer

port = int(os.environ.get("WEB_TEST_PORT", "18765"))
smoke = sys.argv[1:] == ["--smoke"]

with TemporaryDirectory() as folder:
    root = Path(folder)
    store = Store(root, root / "runs")
    if not smoke:
        from datetime import datetime, timezone
        import json
        import subprocess

        checkout = root / "checkout"
        checkout.mkdir()
        for args in (["init", "-b", "main"],
                     ["remote", "add", "origin", "https://github.com/jonasermert/softwarefactory.git"],
                     ["-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                      "commit", "--allow-empty", "-m", "fixture"]):
            subprocess.run(["git", *args], cwd=checkout, capture_output=True, check=True)
        links = root / "checkouts.json"
        links.write_text(json.dumps({"softwarefactory":str(checkout)}))
        os.environ["FACTORY_WEB_CHECKOUTS"] = str(links)

        def summary(key):
            if key != "softwarefactory":
                return {"status": "disabled"}
            now = datetime.now(timezone.utc).isoformat()
            return dict(repository="jonasermert/softwarefactory", repositoryId=1000000001,
                        issues=[dict(number=n, title=f"Test order {n}", state="OPEN", date=now)
                                for n in (78, 79)], pulls=[], commits=[], status="ok", fetchedAt=now)

        store.github.get = summary
    store.access.bootstrap("admin", "test-only-password")
    with store.access.transaction() as db:
        store.access.save_user(db, dict(name="reviewer", role="operator", enabled=True,
            projects=["softwarefactory"], password="test-only-password"), True)
        store.access.save_user(db, dict(name="viewer", role="viewer", enabled=True,
            projects=["softwarefactory"], password="test-only-password"), True)
    with ThreadingHTTPServer(("127.0.0.1", 0 if smoke else port), None) as server:
        server.RequestHandlerClass = handler(store, WEB, server.server_port)
        if smoke:
            from scripts.web_smoke import check
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                check(server.server_port)
            finally:
                server.shutdown()
                thread.join()
        elif sys.argv[1:] == ["--pipe"]:
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                print(f"ready {server.server_port}", flush=True)
                sys.stdin.buffer.read(1)
            finally:
                server.shutdown()
                thread.join()
        else:
            server.serve_forever()
