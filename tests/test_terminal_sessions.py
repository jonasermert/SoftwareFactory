import os
import time
import unittest
from unittest.mock import patch

from scripts.access import Denied
from scripts.project_terminal import Job
import test_project_terminal as fixture


class Sessions(unittest.TestCase):
    git,commit,send,request = (getattr(fixture.TerminalTests,k)
        for k in ("git","commit","send","request"))

    def setUp(self):
        fixture.TerminalTests.setUp(self)
        self.send("account",action="create",name="second",role="admin",
                  projects=[],enabled=True,password=self.password)
        token,sid=self.store.access.login(dict(name="second",password=self.password))
        with self.store.access.transaction() as db:
            self.other=self.store.access.current(db,token,str(sid))
        self.terminal=self.store.terminal

    def add_preview(self):
        row=Job((self.other["sid"],"second"),"demoexpenses",["generate","model","x"],object())
        row.finished=time.monotonic()
        row.state="preview"
        self.terminal.jobs[row.id]=row
        return row

    def test_account_disabled(self):
        row=self.add_preview()
        self.send("account",action="update",name="second",role="admin",projects=[],enabled=False)
        self.assertNotIn(row.id,self.terminal.jobs)
        self.assertRaises(Denied,self.terminal.handle,dict(op="list"),self.other)

    def test_timeout(self):
        row=self.add_preview()
        with self.store.access.transaction() as db:
            db.execute("UPDATE sessions SET expires=0 WHERE id=?",(self.other["sid"],))
        self.terminal.sweep()
        self.assertTrue(row.stop.is_set())
        self.assertNotIn(row.id,self.terminal.jobs)

    @unittest.skipIf(os.name=="nt","POSIX fixture")
    def test_revoke_one_running_session_then_logout(self):
        self.store.projects["other-app"]=dict(self.store.projects["demoexpenses"])
        links=self.store.overview.links
        links.save(dict(links.links(),**{"other-app":str(self.repo)}))
        # Two independent process slots. Checkout identity is tested separately.
        with patch.object(self.terminal,"location",return_value=(self.repo,"head")):
            mine=self.request("start",command="assets list")
            other=self.terminal.handle(dict(op="start",project="other-app",command="assets list"),self.other)
        first=self.terminal.jobs[mine["id"]]
        second=self.terminal.jobs[other["id"]]
        self.send("account",action="revoke",sid=self.other["sid"])
        second.worker.join(4)
        self.assertEqual(second.state,"cancelled")
        self.assertNotIn(second.id,self.terminal.jobs)
        self.assertFalse(first.stop.is_set())
        self.assertIn(first.id,self.terminal.jobs)
        self.send("account",action="logout")
        first.worker.join(4)
        self.assertEqual(first.state,"cancelled")
        self.assertEqual(self.terminal.jobs,{})
