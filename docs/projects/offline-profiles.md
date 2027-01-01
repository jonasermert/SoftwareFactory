# Offline test operation

In Web and Windows, evaluate your own data in the appropriate phase. Use synthetic examples only.

Phase 281 simulating transmission times in milliseconds. sizes contains the byte number per request. drop indicates the probability of failure.

```json
{"seed":7,"requests":2,"drop":0.2,"jitter":{"latencyMs":25,"spreadMs":5,"bytesPerSecond":500,"sizes":[200,800]}}
```

Phase 282 accepts under cache an object with entries as a list. Using online equal false an empty cache and then compare a saved entry.

Phase 286 shows per conflict baseline, local and remote version in this order. present distinguishes a deletion from an explicit zero. Without choice, a competing change remains open. In rules, set the field name to local, remote or defer and re-evaluate it.

```json
{"base":{"snapshot":{"name":"A"},"rules":{}},"local":{},"remote":{"name":"B"}}
```
