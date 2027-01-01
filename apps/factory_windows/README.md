# Software Factory · Windows app

The Windows app is a Flutter app with its own copy of the dashboard in `lib/dashboard`. It starts the Dart server as a child process and talks to it through a private pipe. The [web dashboard](../factory_dashboard/README.md) is a separate app. Both share the parts without a UI, such as the German texts and the guides, from `apps/factory_dashboard/lib`.

```sh
flutter pub get --enforce-lockfile
cd apps/factory_windows
dart analyze
flutter test --no-pub
```

The build uses the adjacent `engine/bin/factory_server.exe` bundle and a separate SoftwareFactory-Dart profile by default. Set `FACTORY_DART_BINARY` to an absolute executable path to include the native pipe contract in `flutter test test/dashboard/platform/desktop_test.dart`. See the [Windows guide](../../docs/platforms/windows.md) for packaging.
