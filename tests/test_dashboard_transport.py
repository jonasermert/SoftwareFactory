"""Exercise the actual page transport with Node fetch against an isolated API."""
from http.server import ThreadingHTTPServer
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from threading import Thread
from unittest import TestCase, skipUnless

from scripts.dashboard import ROOT, Store, handler


class TransportTests(TestCase):
    @skipUnless(shutil.which("node"), "Node.js with native fetch required")
    def test_conditional_round_trip(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            store = Store(root, root / "runs")
            store.github.targets.clear()
            store.shared.clear()
            store.access.bootstrap("admin", "local-test-password")
            web = ROOT / "apps/web"
            with ThreadingHTTPServer(("127.0.0.1", 0), None) as server:
                server.RequestHandlerClass = handler(store, web, server.server_port)
                thread = Thread(target=server.serve_forever, kwargs={"poll_interval": 0.02})
                thread.start()
                try:
                    subprocess.run(["node", "--input-type=module", "-e", """
import assert from 'node:assert/strict';
const origin = process.argv[1];
import { api, safe } from "./apps/web/src/api.ts";
const window = {};
const codes = [];
const login = await fetch(origin+'/api/login',{method:'POST',
  headers:{Origin:origin,'Content-Type':'application/json'},
  body:JSON.stringify({name:'admin',password:'local-test-password'})});
assert.equal(login.status,200);
const Cookie = login.headers.get('set-cookie').split(';')[0];
const nativeFetch = fetch;
const localFetch = async (path, options) => {
  const response = await nativeFetch(origin+path, {
    ...options, headers: {...options.headers, Cookie, Origin: origin}
  });
  codes.push(response.status);
  return response;
};
globalThis.fetch = localFetch;
window.factoryRequest = async (path, body) => {
  try {return JSON.stringify(await api(path, body ? JSON.parse(body) : undefined))}
  catch (error) {if(error.code===304)return ""; if(error.code===409)return "conflict";throw error}
};
window.factoryOpen = url => {if (safe(url)) window.open(url)};
const read = () => window.factoryRequest('snapshot','');
const write = data => window.factoryRequest('tasks',JSON.stringify(data));
assert.equal(JSON.parse(await read()).tasks.length,0);
assert.equal(await read(),'');
const created = JSON.parse(await write({project:'softwarefactory',title:'Review'}));
assert.equal(created.tasks[0].state,'todo');
assert.equal(await read(),'');
const update = {id:created.tasks[0].id, from:'todo', state:'doing'};
const other = await nativeFetch(origin+'/api/tasks', {method:'POST',
  headers:{Cookie,Origin:origin,'Content-Type':'application/json'},body:JSON.stringify(update)});
assert.equal(other.status,200);
assert.equal(await write(update),'conflict');
assert.equal(JSON.parse(await read()).tasks[0].state,'doing');
assert.equal(await read(),'');
assert.deepEqual(codes,[200,304,200,304,409,200,304]);
const id = created.tasks[0].id;
const edit = {id,revision:2,patch:{priority:'high',description:'**Review**'}};
const card = JSON.parse(await write(edit)).tasks[0];
assert.equal(card.priority,'high');
assert.equal(card.revision,3);
assert.equal(await write({id,revision:2,comment:'stale'}),'conflict');
const noted = JSON.parse(await write({id,revision:3,comment:'Mobile verified'})).tasks[0];
assert.equal(noted.events[0].message,'Mobile verified');
assert.equal(noted.events.length,4);
const remote = await window.factoryRequest('github',JSON.stringify({project:'softwarefactory'}));
assert.equal(JSON.parse(remote).status,'disabled');
const monitor = JSON.parse(await window.factoryRequest("monitor",JSON.stringify({action:"status"})));
assert.deepEqual(monitor.rows,[]);
const portfolio = JSON.parse(await window.factoryRequest("overview",JSON.stringify({action:"status"})));
assert.ok(portfolio.rows.some(r=>r.key==="demomeals"));
assert.equal(portfolio.tools,false);
assert.equal(await read(),'');
const payload = await window.factoryRequest('analytics',JSON.stringify({unit:'day',project:null}));
assert.equal(JSON.parse(payload).report.timeline instanceof Object,true);
assert.equal(Object.keys(JSON.parse(payload).report.timeline).length,14);
assert.ok(JSON.parse(payload).csv.includes('EURMicros'));
assert.equal(await read(),'');
const knowledge=await window.factoryRequest('knowledge',JSON.stringify({project:'softwarefactory',query:'test',mode:'hybrid'}));
assert.equal(JSON.parse(knowledge).status,'disabled');
assert.equal(await read(),'');
const pilots = await window.factoryRequest('pilots',JSON.stringify({action:'list'}));
assert.deepEqual(JSON.parse(pilots).projects,[]);
assert.equal(await read(),'');
let opened;
window.open = url => { opened = url; };
window.factoryOpen('https://example.org/');
assert.equal(opened,undefined);
window.factoryOpen('https://github.com/jonasermert/softwarefactory/pull/31');
assert.equal(opened,'https://github.com/jonasermert/softwarefactory/pull/31');
const source = 'https://github.com/jonasermert/softwarefactory/blob/'+'a'.repeat(40)+'/scripts/evidence.py#L30-L33';
window.factoryOpen(source);
assert.equal(opened,source);
""", f"http://127.0.0.1:{server.server_port}"], cwd=ROOT, check=True, timeout=15)
                finally:
                    server.shutdown()
                    thread.join()
