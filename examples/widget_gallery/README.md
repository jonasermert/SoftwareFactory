# Flutter Component Gallery

The web entry point is checked in. From this directory, resolve the locked dependencies with `flutter pub get --enforce-lockfile`. For a self-contained web build use `flutter build web --release --no-pub --no-web-resources-cdn`. Serve the contents of `build/web` over HTTP. For a native Windows project, run `flutter create --platforms=windows .` in a separate working copy on Windows and review the diff.

Run `flutter test`, then launch with `flutter run -d chrome` or `flutter run -d windows`. Compare two examples at the 480 logical pixel breakpoint or adjust the width of the first preview continuously. All data is local.

Register an entry for own components in entries with package name, component name, source path and the associated builders. The preview shows missing states explicitly.

The archive and search packages each register a Folder. Select the error chip before switching to search. A missing error builder must be listed, and the archive example must disappear. All four columns use the chosen text scale and direction. The preview stacks vertically at 479 logical pixels and uses a row starting at 480.

Run `flutter test --no-pub -r expanded` after resolving the package. The same Flutter tests exercise both Android and iOS tap target guidelines. The deliberately unpadded 16-pixel control fails both, while the registered IconButton passes. These are framework checks. Run the native Windows build on Windows before platform acceptance.
