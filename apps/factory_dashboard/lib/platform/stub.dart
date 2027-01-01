/// Access to the browser. Component tests run without one.
library;

export 'no_browser.dart' if (dart.library.js_interop) 'browser_hooks.dart';
