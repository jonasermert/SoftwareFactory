import os
import time
import unittest
from unittest.mock import patch

import test_work_orders as orders
from scripts.project_terminal import parse, MAX_OUTPUT
from scripts.access import Denied


class TerminalTests(unittest.TestCase):
    git, commit, send = orders.OrderTest.git, orders.OrderTest.commit, orders.OrderTest.send

    def setUp(self):
        orders.OrderTest.setUp(self)
        self.git("remote","set-url","origin","https://github.com/sample_apps/demoexpenses.git")
        (self.repo/"pubspec.yaml").write_text("name: demoexpenses\ndependencies:\n  flutter:\n    sdk: flutter\n")
        self.store.overview.links.save({"demoexpenses":str(self.repo)})
        self.binary = self.root/"cli test"
        self.binary.write_text("""#!/usr/bin/env python3
import time,os,sys
if "--version" in sys.argv:
    print("cli 0.1.0")
    sys.exit(0)
print(os.path.basename(os.getcwd()),*sys.argv[1:],flush=True)
if 'assets' in sys.argv: time.sleep(20)
if 'validate' in sys.argv: sys.exit(7)
if '--help' in sys.argv: print('x'*50000)
""")
        self.binary.chmod(0o700)
        env = patch.dict(os.environ,FACTORY_CLI=str(self.binary))
        env.start()
        self.addCleanup(env.stop)

    def request(self,op,status=200,**fields):
        return self.send("overview",status,action="cli",project="demoexpenses",op=op,**fields)

    def wait(self, job):
        for _ in range(100):
            row=self.request("poll",id=job["id"])
            if row["state"]!="running":
                return row
            time.sleep(.025)
        self.fail("CLI did not stop")

    def test_close_waits_for_receipt_after_process_exit(self):
        from unittest.mock import Mock
        job = Mock(finished=time.monotonic())
        job.worker.is_alive.return_value = True
        self.store.terminal.jobs["pending-receipt"] = job
        self.store.terminal.close()
        job.stop.set.assert_called_once()
        job.worker.join.assert_called_once_with(timeout=6)
        self.store.terminal.jobs.clear()

    def test_policy(self):
        for s in ("cli info; ls","cli --project secret","cmd","cli info\npwd","cli $(id)","cli build apk"):
            self.assertRaises(Denied,parse,s,"demoexpenses")
        self.assertRaises(Denied,self.store.terminal.handle,{"op":"list"},{"role":"viewer"})
        self.git("remote","set-url","origin","https://github.com/sample_apps/other.git")
        self.request("start",400,command="cli info")

    @unittest.skipIf(os.name=="nt","POSIX fixture executable")
    def test_process(self):
        row=self.wait(self.request("start",command="cli info"))
        self.assertEqual(row["code"],0)
        self.assertEqual(row["output"].strip(),"repo info")
        self.assertRaises(Denied,self.store.terminal.handle,
            dict(op="poll",project="demoexpenses",id=row["id"]),dict(role="admin",name="other",sid=99))
        self.assertEqual(self.wait(self.request("start",command="config validate"))["code"],7)
        large=self.wait(self.request("start",command="--help"))
        self.assertTrue(large["truncated"])
        self.assertEqual(len(large["output"]),MAX_OUTPUT)
        job=self.request("start",command="assets list")
        self.request("start",400,command="info")
        self.request("cancel",id=job["id"])
        self.assertEqual(self.wait(job)["state"],"cancelled")

    def test_contract_catalog_and_cli(self):
        import json
        import subprocess
        import sys
        from scripts import cli_contract as contract
        catalog = self.request("list")
        self.assertEqual(catalog["readiness"]["package"], ".")
        self.assertEqual(catalog["schema"], contract.SCHEMA)
        for command, item in zip(catalog["commands"], catalog["capabilities"], strict=True):
            self.assertEqual(command, "cli " + " ".join(a["value"] for a in item["arguments"]))
            self.assertEqual(contract.describe(parse(command, "demoexpenses")[0]), item)
        self.assertEqual(contract.version("cli 0.1.0\n"), "0.1.0")
        self.assertIsNone(contract.version("cli 0.1.0\nextra"))
        cli = [sys.executable, "-m", "scripts.cli_contract", "demoexpenses"]
        report = json.loads(subprocess.check_output(cli + ["cli check --dry-run", "--exit-code", "64"]))
        self.assertEqual(report["hint"], contract.diagnostic("failed", 64))
        self.assertEqual(report["effect"], "dry-run")
        self.assertNotEqual(subprocess.run(cli + ["cli unknown"], capture_output=True).returncode, 0)
        self.request("start", 400, command="cli unknown")

    @unittest.skipIf(os.name=="nt","POSIX fixture executable")
    def test_process_receipt_and_output_isolation(self):
        job = self.request("start", command="info")
        result = self.wait(job)
        self.assertGreater(result["revision"], 0)
        self.assertEqual(result["hint"], "Order completed.")
        self.store.terminal.jobs[job["id"]].worker.join(3)
        with self.store.access.transaction() as db:
            receipt = db.execute("SELECT target FROM audit WHERE action='cli.finish'").fetchone()
        self.assertEqual(receipt[0], "demoexpenses/" + job["id"] + "/passed/0")

    @unittest.skipIf(os.name=="nt","POSIX fixture executable")
    def test_http_desktop_and_local_contract(self):
        import json
        import subprocess
        import sys
        command = "cli info"
        desktop = self.wait(self.request("start", command=command))
        cli = json.loads(subprocess.check_output([sys.executable, "-m", "scripts.cli_contract",
                                                 "demoexpenses", command, "--exit-code", "0"]))
        with orders.ThreadingHTTPServer(("127.0.0.1", 0), None) as server:
            server.RequestHandlerClass = orders.handler(self.store, self.root, server.server_port)
            base = f"http://127.0.0.1:{server.server_port}"
            headers = {"Origin": base, "Content-Type": "application/json"}
            orders.Thread(target=server.serve_forever, args=(.02,), daemon=True).start()
            try:
                def post(path, **body):
                    req = orders.Request(base + "/api/" + path, json.dumps(body).encode(), headers)
                    with orders.urlopen(req, timeout=5) as response:
                        if path == "login":
                            headers["Cookie"] = response.headers["Set-Cookie"].split(";")[0]
                        return json.load(response)
                post("login", name="admin", password=self.password)
                shared = dict(action="cli", project="demoexpenses")
                self.assertEqual(post("overview", **shared, op="list")["jobs"], [])
                web = post("overview", **shared, op="start", command=command)
                for _ in range(100):
                    if web["state"] != "running":
                        break
                    time.sleep(.025)
                    web = post("overview", **shared, op="poll", id=web["id"])
                for result in (desktop, web):
                    self.assertEqual({key:result[key] for key in cli}, cli)
            finally:
                server.shutdown()

    @unittest.skipIf(os.name=="nt","POSIX fixture executable")
    def test_version_observations_expire_on_binary_change(self):
        self.assertIsNone(self.request("list")["cliVersion"])
        self.wait(self.request("start", command="--version"))
        self.wait(self.request("start", command="info"))
        catalog = self.request("list")
        self.assertEqual(catalog["cliVersion"], "0.1.0")
        self.assertIn("cli info", catalog["observed"])
        self.binary.write_text("#!/bin/sh\nexit 0\n")
        self.assertEqual(self.request("list")["observed"], [])
