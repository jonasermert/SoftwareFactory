# Runner under load and after failures

## Control in Web and Windows

Opening **Tasks → Approval center → Operations → Testing machines**. As an administrator, you can use a computer with **Leave to run-off** Blocking for new orders. Ongoing audits can continue to transmit results and confirmations of termination. With **Contracts shall be subject to** Remove the manual lock. Load and time limits apply regardless of.

The local client sends the shipping time in Unix seconds at Heartbeat. More than 30 Seconds difference to reception time block new reservations. Network delays can be included in the value. A normal follow-up value cancels this lock again. On systems with getloadavg, the one-minute load is divided by the number of logical CPUs. This is an approximation. With `--load-percent 95` an externally measured integer value of 0 until 100 handed over, even under Windows. From 90 % The runner does not accept new orders. Only a value of at most 70 % unlocks the automatic lock. Older clients without metrics remain compatible.

## Crash recovery and acknowledgement replay

```sh
factory soak soak.jsonl --cycles 5000 --mib 512 --ms 2000
factory soak soak.jsonl --read --mib 512 --ms 2000
```

The first command requires a new log path. A child commits four jobs in a disposable SQLite board. The parent terminates it during a second, uncommitted transaction and runs recovery twice. The queue and the latest event for each job must agree. Jobs that were running or cancelling remain interrupted for manual review.

Every third upload loses its acknowledgement on a local IPv4 loopback connection. The runner reopens the real SQLite outbox and checks the receiver before retrying. Each pass requires exactly one remote write, the expected event ID and an empty pending queue. The JSONL records contain counts, latencies, memory samples, injected faults and consistency results. The recovery verdict is available only in the first command's output.

Use a compiled operator and server when measuring memory. Dart records process resident bytes as `dartRssBytes` with `memoryMetric` set to `dart.processRss`. The legacy JSON fields `pythonBytes` and `maxPythonBytes` mirror that value for compatibility with existing readers. Old logs without this marker contain Python tracemalloc measurements. Keep those series separate. Reading a mixed series fails. Choose the memory and latency thresholds for the runner being evaluated.
