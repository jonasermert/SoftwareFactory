# Resuming a confirmed step

Use a trusted local SQLite file. The calling coordinator checks account permissions before recording an action.

```dart
import 'dart:io';
import 'package:factory_server/factory_server.dart';

void main() {
  final jobs = WorkerCheckpoints(File('local-worker.sqlite3'));
  jobs.record('sample', 0, 'operator', 'start', fields: {'limit': 20});
  jobs.record('sample', 1, 'operator', 'result',
      fields: {'confirmed': true, 'cost': 4});
  print(jobs.history('sample').last['state']);
}
```

Each accepted action advances the revision. The cursor counts only confirmed steps. Repeated failures, unclear requirements and exhausted budgets pause a job. Resolve the reasons and provide a written resolution before resuming. A higher budget requires an operator decision. A handover changes the owner and role and stores a digest of the evidence. Stale revisions and the previous owner cannot advance the job.
