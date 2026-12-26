# Isolated journey fixtures

Use one Dart adapter per target. Each receives a loopback URI and a temporary bearer key. Send the key only to the supplied origin in the Authorization header. Keep it out of test reports and disable redirects in the client.

```dart
import 'package:factory_server/factory_server.dart';

final report = await exerciseJourneys(routes, approvedDigest, {
  'web': webProbe,
  'desktop': desktopProbe,
});
```

The routes map pairs local paths with synthetic JSON responses. Before approval, compute the revision with `journeyDigest(routes)` from `package:factory_reports/lab.dart` and record it in the test profile. Pass that stored revision to subsequent runs. Fixture drift stops the run before any adapter starts.

One to eight adapters can run concurrently. Each uses a different port, token and visit counter. A successful GET returns `X-Visit` and `X-Fixture`. All endpoints close after the adapters finish, including when a probe fails.
