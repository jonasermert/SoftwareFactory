# Offline synchronization with synthetic data

Run `factory sync-fixture` at the factory root. To select a port, add `--port PORT`. The process prints its IPv4 loopback URL including `/changes`. It creates a disposable SQLite database and removes it on normal shutdown. Use synthetic data only. There is no user login. The fixture rejects a different Host header and requests with a nonempty Origin header.

Send a POST with `Content-Type: application/json` and a content length of 1 to 1024 bytes.

```json
{"id":"attempt-1","key":"item","value":42}
```

The operation ID and key each allow 1 to 64 lowercase letters, digits, hyphens or underscores. Use an integer for a stored value. **Zero is a value.** To delete an item, send a new operation with JSON `null`.

```json
{"id":"attempt-2","key":"item","value":null}
```

A new event returns HTTP 201. Retrying an identical event returns HTTP 200 and the original sequence with `duplicate` set to true. A changed operation with the same ID returns HTTP 409.

Start with GET `/changes?limit=10`. When `more` is true, use the last sequence as `after` and keep `until` from the first response. For the next synchronization window use the previous `until` as `after` and omit the upper bound. Apply events in sequence and remove each key marked `deleted`. The default page size is 50 and the maximum is 100.
