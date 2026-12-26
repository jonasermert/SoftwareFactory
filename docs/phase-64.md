# Phase 64 · Versioning test environments and explaining differences

**Operations → Test environments** compares two stored run profiles or one run with the current checkout. `factory environment DIR` exports the same profile for a selected package folder. The version data comes from the local Git, Python and Flutter cache metadata including the bundled Dart SDK.

Profiles contain hashes of known lock files. Missing information remains unknown. The test pair varies Flutter and pubspec.lock and checks that paths and lock file contents are not exported.
