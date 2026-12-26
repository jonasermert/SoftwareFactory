# HTTP contract and widget

Run `flutter test test/notes_test.dart` with the Dart VM and a free loopback port. The client connects only to 127.0.0.1 and refuses redirects.

The storage adapter and local HTTP client read the same synthetic note. The widget test covers loading, success, retry after HTTP 503 and validation errors after HTTP 422. Unknown statuses map to Status.unknown and retain the original value on serialization.

The [versioned payloads](test/notes_versions.json) include an incompatible title rename. A frozen v1 decoder and the current adapter each read v1, the rejected rename, v2 with an optional tag and v1 again after rollback. Missing tags stay absent. The widget shows “Not available” for a second 503, HTTP 500 or a redirect. Each test enforces the request count and closes its loopback server. Run in a VM test environment on Linux or Windows. This loopback harness is separate from the Flutter web transport.
