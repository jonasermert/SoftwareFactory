"""Read-only smoke test of the dashboard running on the local loopback port."""
import hashlib
import json
from urllib.error import HTTPError
from urllib.request import urlopen

from scripts.verify import REQUIRED_WEB


def check(port=8765):
    def get(path):
        with urlopen(f"http://127.0.0.1:{port}/{path}", timeout=10) as response:
            if response.status != 200:
                raise RuntimeError(f"Unexpected status for {path}")
            return response.read()

    index = get("")
    if b"/factory.js" not in index or get("status") != index:
        raise RuntimeError("React entry point missing")
    hashes = json.loads(get("version.json"))["hashes"]
    for asset in sorted(REQUIRED_WEB - {"version.json"}):
        payload = get(asset)
        if not payload or hashes.get(asset) != hashlib.sha256(payload).hexdigest():
            raise RuntimeError(f"Missing or damaged asset {asset}")
    status = json.loads(get("api/status"))
    if set(status) != {"at", "components", "history", "incidents", "stored", "bulletins"}:
        raise RuntimeError("Unexpected public fields")
    fields = {"component", "stage", "severity", "published", "at"}
    if not isinstance(status["bulletins"], list) or any(
        not isinstance(row, dict) or set(row) != fields or
        any(not isinstance(row[k], str) for k in fields - {"at"}) or
        type(row["at"]) is not int for row in status["bulletins"]
    ):
        raise RuntimeError("Unexpected public bulletin")
    if not status["stored"] or not all(status["components"].get(k) is True
                                       for k in ("api", "board", "catalog")):
        raise RuntimeError("Dashboard services are not ready")
    try:
        get("api/snapshot")
    except HTTPError as error:
        if error.code != 401:
            raise
        error.close()
    else:
        raise RuntimeError("Snapshot accessible without authentication")


if __name__ == "__main__":
    check()
    print("Web smoke test passed")
