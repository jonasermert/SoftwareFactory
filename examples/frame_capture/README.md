# Controlled widget recordings

Run `flutter test` from `examples/frame_capture`. To capture your own widgets, add the test package as a local dev dependency and wrap the capture area in a `RepaintBoundary`.

```dart
await settle(tester, limit: 90);
final frames = await sequence(tester, find.byKey(key), [0],
    masks: [const Rect.fromLTWH(4, 8, 120, 32)]);
await File('home.png').writeAsBytes(frames[0]!);
```

To capture an animation immediately after setup, skip settling and pass `[0, 100, 200]` as offsets in milliseconds from the start of the sequence. Each PNG uses a fresh surface with a pixel ratio of 1. Specify masks in logical pixels relative to the captured area. Review the entire image before sharing.

## Compare a deliberate four-pixel change

From the repository root with the workspace resolved, use an output path outside the checkout. The report contains only a synthetic button.

```sh
export FACTORY_FRAME_REPORT="$PWD/../button-frames.json"
(cd examples/frame_capture && flutter pub get && flutter test --no-pub)
dart packages/factory_cli/bin/factory.dart golden-regions "$FACTORY_FRAME_REPORT"
```

Two stable captures must match. Moving the button four pixels right changes pixels only in the button area. The report lists bounding boxes. A candidate is unreviewed by default and self-approval is rejected. The masking test decodes every exported pixel and checks for embedded text and EXIF metadata. The test clock controls animation offsets. Windows users can set the same environment variable in PowerShell.
