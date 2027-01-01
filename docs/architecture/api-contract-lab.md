# API contracts and test servers

In the dashboard select the API contract lab. Phase 291 resolves up to 32 levels of local JSON references and reports cycles, depth limits, missing targets and external references. It never loads external documents. In phase 292 use `operations` in the old and new contracts to map operation names to response types. Check `removedOperations` and `changedResponses` for affected clients.

Save synthetic GET responses in `routes.json`. Each value contains an HTTP status code followed by a JSON response body.

```json
{"routes":{"/notes":[200,["one","two"]],"/notes?page=2":[503,{"retry":true}]}}
```

Run `factory api-fixture routes.json` and append `/notes` to the printed address. The process binds only to a free port on `127.0.0.1`. Both the path and query must match. Unknown targets return HTTP 404 with a JSON null body. Press Ctrl+C to stop the server. The dashboard example stays a simulation.

Phases 295–300 cover per-call faults, repeated IDs, stale responses, generator output, compatibility and retries. In phase 295 set `faults` to `{"notes":{"2":503}}` to fail only the second call to `notes`. Counts start at one for each route.
