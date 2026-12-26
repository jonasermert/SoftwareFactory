# Scroll profile

In a test checkout, run `flutter create --platforms=android .` to generate the Android platform files. Profile the synthetic list twice on the same approved device at the same screen size.

```sh
flutter drive --profile -d "$DEVICE" --driver=test_driver/integration_test.dart --target=integration_test/scroll_test.dart --dart-define=SLOW_ROW=true
```

Save the first report, then run again with `SLOW_ROW=false`. Find `factory.synthetic.row.24` in `scrollTimeline`. The `scrollSummary` section records time from Dart entry to the first simulated tap and cache size around each scroll step. The measurement excludes native startup and describes only this synthetic example.

## Local VM regression

From this example on a Flutter SDK host, run the two commands sequentially.

```sh
flutter pub get
flutter test --enable-vmservice --dart-define=SLOW_ROW=true test/scroll_timeline_test.dart
flutter test --enable-vmservice --dart-define=SLOW_ROW=false test/scroll_timeline_test.dart
```

The widget test traces Dart events on the local test VM. It requires a timeline entry of at least 24 ms with the injection and rejects that marker after removal. Each run performs 15 drags of 240 logical pixels over 400 ms and prints 16 samples of decoded image bytes. With a temporary 12-entry cache limit it checks that the cache fills, stays bounded and retains larger images as the list advances. Small differences in samples are expected during asynchronous decoding. Use the Android procedure above for hardware frame timings.
