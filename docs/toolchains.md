# Examine two Flutter projects with separate SDKs

The local tool works with two separate, trusted project copies and already installed SDKs. Paths stored in the project are not started as programs. The SDK paths come exclusively from the explicit host arguments. Existing Web and Windows audits continue to use their own configuration.

## Logging selection

```sh
dart run packages/factory_cli/bin/factory.dart toolchain --sdk fvm=/opt/flutter-3.41.0 --sdk local=/opt/flutter-3.44.0 --cache ../factory-cache --lock ../pair.json ../app-a ../app-b
```

Replace the example paths with absolute SDK paths. Under Windows, for example `--sdk "local=C:\Tools\flutter"` Possible. Every project root needs a pubspec.yaml with environment.sdk. The resolver reads .fvmrc and .fvm/fvm_config.json from the respective project root. It supports stable three-part versions, any, caret and space-separated comparison expressions such as `>=3.10.0 <4.0.0`. In the event of conflicts or unknown expressions, it breaks off. Without pin wins the highest matching Flutter version. For the same versions, the input order applies.

The first call only generates the specified new lock file. It contains manifest hash, requirements, SDK origin, Flutter revision, Flutter and Dart version, host system and architecture. The local edition also shows the two pub cache paths. The lock file checks metadata and does not replace signature checking of the tool files.

## Offline bauen

The selected SDKs must be fully prepared. Fill the issued cache directories in advance with the required, released packages. For a real version comparison, check two different versions. Use the same order and lock file for the build.

```sh
dart run packages/factory_cli/bin/factory.dart toolchain --sdk fvm=/opt/flutter-3.41.0 --sdk local=/opt/flutter-3.44.0 --cache ../factory-cache --lock ../pair.json --build ../app-a ../app-b
```

The second call starts first per project via the respective Flutter Tools snapshot `pub get --offline` and if successful `build web --no-pub`. The steps can change project files and build directories. The offline switch concerns packet resolution. For a completely net-free attempt to additionally isolate the host. A local build can run project-specific code.

The report compares phase, exit code and duration. Also two same errors result in a failed run. If there is an error, the original console outputs are suppressed. For a change back, use the older compatible SDK-status with the appropriate manifest version and the associated lock file again. For real acceptance, secure both reports and project commits. The tests simulate the processes and prove selection, simultaneity and cache separation.
