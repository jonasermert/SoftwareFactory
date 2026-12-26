from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import tempfile
from threading import Barrier, Thread
import unittest
from urllib.request import Request, urlopen
from urllib.error import HTTPError

from scripts.dashboard import Store, ThreadingHTTPServer, handler


class ParallelSessions(unittest.TestCase):
    def test_isolated_logout(self):
        with tempfile.TemporaryDirectory() as folder, ThreadingHTTPServer(("127.0.0.1", 0), None) as server:
            root = Path(folder)
            store = Store(root, root / "runs")
            server.RequestHandlerClass = handler(store, root, server.server_port)
            store.access.bootstrap("operator", "test-only-password")
            base = f"http://127.0.0.1:{server.server_port}"
            thread = Thread(target=server.serve_forever, kwargs={"poll_interval": 0.02})
            thread.start()
            ready = Barrier(3, timeout=15)

            def client(index):
                headers = {"Origin": base, "Content-Type": "application/json"}
                def call(endpoint, body=None):
                    data = None if body is None else json.dumps(body).encode()
                    return urlopen(Request(base + "/api/" + endpoint, data, headers), timeout=10)
                with call("login", dict(name="operator", password="test-only-password")) as response:
                    headers["Cookie"] = response.headers["Set-Cookie"].split(";")[0]
                    sid = json.load(response)["sid"]
                ready.wait()
                with call("snapshot") as response:
                    self.assertEqual(json.load(response)["user"]["sid"], sid)
                ready.wait()
                if not index:
                    with call("account", dict(action="logout")) as response:
                        self.assertTrue(json.load(response)["signedOut"])
                ready.wait()
                if index:
                    with call("snapshot") as response:
                        self.assertEqual(json.load(response)["user"]["sid"], sid)
                else:
                    with self.assertRaises(HTTPError) as denied:
                        call("snapshot")
                    denied.exception.close()
                    self.assertEqual(denied.exception.code, 401)
                return sid

            try:
                with ThreadPoolExecutor(max_workers=3) as pool:
                    self.assertEqual(len(set(pool.map(client, range(3)))), 3)
            finally:
                server.shutdown()
                thread.join()
                store.overview.monitor.close()
