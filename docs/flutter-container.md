# Check Flutter offline

Select a trusted, cleaned project folder without credentials on a Linux Docker host. The entire folder is readable by the image. Prepare a local image for UID 1000 with Dart and Flutter on PATH, a warmed SDK and dependencies in PUB_CACHE. Its tools must work with a read-only root filesystem. The project and the standalone worker file in this checkout must be readable by the container user.

```sh
factory flutter-container ../my_app "$IMAGE_WITH_DIGEST" --cores 2 --memory 2048 --seconds 600
```

Supply the image by digest, for example `registry.example/flutter@sha256:` followed by all 64 lowercase hex characters. Review the printed plan before adding `--run`. Docker must report support for CPU quota and period, memory, swap and PID limits. The operator blocks the run if those controls are unavailable. It never pulls the image.

The Dart worker copies the read-only source into a private tmpfs at /work, preserving symlinks without traversing them. It runs `flutter pub get --offline` followed by `flutter test --no-pub --machine` with networking disabled. Half the memory budget is available for the working copy. A timeout or interruption triggers cleanup of the newly assigned container name only.
