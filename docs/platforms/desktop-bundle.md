# Check desktop packages locally

Resolve the workspace dependencies at the repository root. On Linux, put `readelf` and `ldconfig` on the path and supply the bundle, its main executable and the desktop entry.

```sh
dart run packages/factory_cli/bin/factory.dart desktop-bundle linux /opt/app app /usr/share/applications/app.desktop
```

The desktop entry must declare an application. Its `Exec` value must start with the absolute executable path. Quote paths containing spaces. The inspector compares direct ELF dependencies of the executable and the shared objects under `lib` with local libraries and the system cache. It never starts the inspected executable. A path mismatch or missing dependency yields a report with exit 1. Tool or input errors yield exit 2. Check ABI compatibility and dynamic loader search order separately.

To inspect an exported macOS entitlements dictionary, use its XML or binary plist.

```sh
dart run packages/factory_cli/bin/factory.dart desktop-bundle entitlements Runner.entitlements
```

The report exposes the sandbox flag and file-access keys explicitly set to true. Verify runtime permissions and file dialogs on macOS separately.
