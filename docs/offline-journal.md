# Reproduction of offline conflicts

A new local test database and use only synthetic data. The database stores all versions in plain text.

```sh
dart run packages/factory_cli/bin/factory.dart offline-journal demo.sqlite event.json
```

The following events, each individually as event.json save and restart the command per step.

```json
{"action":"queue","account":"a","operation":"1","versions":{"base":{"title":"A"},"local":{"title":"B"},"remote":{"title":"C"}}}
```

```json
{"action":"resolve","account":"a","operation":"1","choose":{"title":"remote"}}
```

```json
{"action":"read","account":"a","operation":"1"}
```

After the decision read shows the selected version. Only a confirmed delivery with action equal to ack and a clear reception completes the process. Until then, account change will remain blocked. Repeats with identical data do not generate a second booking. The CLI does not send data to a server.

```json
{"action":"ack","account":"a","operation":"1","receipt":"r1"}
```

The Dart implementation can reopen the same local `factory_events` table. Use a dedicated test database in a trusted directory. It records versions, decisions and receipts as plain text. Reusing an operation with different versions or acknowledging it with a different receipt is rejected.
