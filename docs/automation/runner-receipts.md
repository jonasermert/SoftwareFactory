# Local runner attempts

Use a dedicated local SQLite file with trusted host permissions. Supply eligible projects and capabilities from the coordinator configuration. All times use the same clock in seconds.

```dart
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';

void main() {
  final queue = RunnerJournal(File('trial.sqlite'));
  queue.enqueue('check-1', 'demo', 'flutter');
  final ticket = queue.claim('host', ['flutter'], ['demo'], 1, 60)!;
  queue.heartbeat(ticket, 10, 60, progress: 'tests');
  final bytes = utf8.encode('example');
  final digest = sha256.convert(bytes).toString();
  print(queue.deliver(ticket, 20, bytes, digest));
  print(queue.reconcile('host', [{...ticket, 'digest': digest}], 21));
}
```

Retrying the same accepted delivery yields `duplicate`. Expired attempts receive a higher generation on reassignment. The journal stores only a checksum for late deliveries. Reconciliation checks both the saved digest and the stored bytes. Keep this database separate from board backups so restoring the board preserves completed receipts. The coordinator remains responsible for authorization and execution.
