import 'dart:async';

import 'package:jaspr/jaspr.dart' show kIsWeb;
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

// The component tests run on the Dart VM. Every function here therefore
// answers without a document as well.

({double width, double height}) windowSize() => kIsWeb
    ? (
        width: web.window.innerWidth.toDouble(),
        height: web.window.innerHeight.toDouble(),
      )
    : (width: 1000, height: 800);

Stream<void> windowResizes() => kIsWeb
    ? const web.EventStreamProvider<web.Event>('resize').forTarget(web.window)
    : const Stream.empty();

Stream<void> windowHistory() => kIsWeb
    ? const web.EventStreamProvider<web.Event>('popstate').forTarget(web.window)
    : const Stream.empty();

Stream<void> visibilityChanges() => kIsWeb
    ? const web.EventStreamProvider<web.Event>('visibilitychange')
          .forTarget(web.document)
    : const Stream.empty();

bool get pageVisible => !kIsWeb || web.document.visibilityState != 'hidden';

/// The browser font size compared with the usual 16 pixels.
double textScale() {
  if (!kIsWeb) return 1;
  final size = web.window
      .getComputedStyle(web.document.documentElement!)
      .fontSize;
  return (double.tryParse(size.replaceFirst('px', '')) ?? 16) / 16;
}

void Function() observeWidth(
  web.Element element,
  void Function(double) changed,
) {
  final observer = web.ResizeObserver(
    ((JSArray<web.ResizeObserverEntry> entries, web.ResizeObserver _) {
      // Wait until the browser finished this layout pass.
      scheduleMicrotask(() => changed(element.clientWidth.toDouble()));
    }).toJS,
  )..observe(element);
  return () => observer.disconnect();
}

/// Replaces the clipboard in tests without a browser.
Future<void> Function(String text)? writeClipboard;

Future<void> copyText(String text) async {
  if (!kIsWeb) return writeClipboard?.call(text);
  await web.window.navigator.clipboard.writeText(text).toDart;
}

/// The address bar. The server serves the same page for every path.
void replaceAddress(String path) {
  if (kIsWeb) web.window.history.replaceState(null, '', path);
}

void pushAddress(String path) {
  if (kIsWeb) web.window.history.pushState(null, '', path);
}

void leavePage() {
  if (kIsWeb) web.window.history.back();
}

String currentPath() => kIsWeb ? web.window.location.pathname : '/';

web.HTMLElement? focusedElement() {
  if (!kIsWeb) return null;
  final active = web.document.activeElement;
  return active is web.HTMLElement ? active : null;
}

void applyPreferences({required bool dark, required String language}) {
  if (!kIsWeb) return;
  web.document.documentElement!
    ..setAttribute('data-theme', dark ? 'dark' : 'light')
    ..setAttribute('lang', language);
}
