# Testing offline travel

Open in the "Offline and Synchronization" test mode. In Phase 290 Use these events under "Evaluate your own data".

```json
{"events":[["offline",""],["write","a"],["conflict","a"],["restart",""],["online",""],["send","a"],["resolve","a"],["send","a"],["restart",""],["send","a"],["ack","a"]]}
```

The first shipment remains blocked. After the conflict decision, the ID lands in the server inventory only once despite repeated delivery. First the receipt removes it from pending. Without the last step, consistently remains wrong. A second conflict decision is rejected.

The simulation serializes the local state as JSON when restarted. It compares confirmed process IDs and simulated server IDs. Use phases 285 and 286 to compare fields. In Phase 283 accept the output as pending of the next call. The same ID may only be used for the same data. In 287 hints are considered relative seconds per attempt. In 288 a cache is considered obsolete from the time it reaches the TTL. In 289 a logged-out account does not receive any actions.
