# Flutter for checks, kept apart from the dashboard and its data.
FROM debian:bookworm-slim
ARG FLUTTER_VERSION=3.50.4
ARG FLUTTER_REVISION=fd84ba6db81a704a5cc59ea539c3ecc244c930b3
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash ca-certificates curl git libglu1-mesa libsqlite3-0 unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/*
# The SDK belongs to root, so project code cannot change it. Flutter's own
# packages stay in the image, because the tool checks them on every start.
RUN git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git /opt/flutter \
    && test "$(git -C /opt/flutter rev-parse HEAD)" = "$FLUTTER_REVISION" \
    && git config --system --add safe.directory /opt/flutter \
    && export CI=true PUB_CACHE=/opt/flutter-packages HOME=/tmp/home && mkdir -p /tmp/home \
    && /opt/flutter/bin/flutter --suppress-analytics precache --linux --no-android --no-ios --no-web \
    && /opt/flutter/bin/flutter --suppress-analytics --version \
    && rm -rf /tmp/home && chmod -R a+rX /opt/flutter-packages
# Flutter looks for two iOS helpers on every start and records their absence in
# the SDK, which is read-only here. They never exist on Linux.
RUN cd /opt/flutter/bin/cache/artifacts && touch libimobiledevice/idevicesyslog libusbmuxd/iproxy
RUN printf '%s\n' '#!/bin/sh' \
    'exec /opt/flutter/bin/cache/dart-sdk/bin/dart --packages=/opt/flutter/packages/flutter_tools/.dart_tool/package_config.json /opt/flutter/bin/cache/flutter_tools.snapshot "$@"' \
    > /usr/local/bin/flutter \
    && chmod 0555 /usr/local/bin/flutter \
    && mkdir -p /flutter /projects /pub-cache \
    && chown 10001:10001 /flutter /projects /pub-cache
COPY infrastructure/flutter/runner.dart /opt/runner.dart
ENV PATH="/opt/flutter/bin/cache/dart-sdk/bin:${PATH}" \
    FLUTTER_ROOT=/opt/flutter FLUTTER_ALREADY_LOCKED=true \
    FLUTTER_SUPPRESS_ANALYTICS=true DART_SUPPRESS_ANALYTICS=true CI=true \
    HOME=/tmp PUB_CACHE=/pub-cache
USER 10001:10001
ENTRYPOINT ["dart", "/opt/runner.dart"]
