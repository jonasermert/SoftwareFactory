# The cross-compiler emits a host-architecture launcher. Select the matching
# launcher from the same Dart SDK for the target instead.
FROM --platform=$BUILDPLATFORM debian:bookworm-slim AS directories
RUN mkdir -p /writable/data /writable/reports /writable/projects /writable/flutter /writable/agent/job /writable/agent/check /writable/agent/control
FROM --platform=$BUILDPLATFORM debian:bookworm-slim AS verified
ARG TARGETARCH
WORKDIR /app
COPY .factory/server-${TARGETARCH}/bundle/lib/libdartaotfactory_server.so .factory/server-${TARGETARCH}/bundle/lib/libsqlite3.so lib/
COPY .factory/server-${TARGETARCH}/factory-commit.txt ./
COPY LICENSE ./
COPY docs/THIRD_PARTY_NOTICES.md docs/
COPY config/projects.yaml config/settings.yaml config/github_ids.json config/
COPY campaigns/regression-pilot.yaml campaigns/ci-observation.json campaigns/pilot-observation.json campaigns/
COPY factory/factory.yaml factory/
COPY factory/workers/ factory/workers/
COPY apps/factory_dashboard/build/dart-web/ apps/factory_dashboard/build/dart-web/
COPY .factory/server-${TARGETARCH}/web-version.json apps/factory_dashboard/build/dart-web/version.json
COPY .factory/server-${TARGETARCH}/inputs-${TARGETARCH}.sha256 /inputs.sha256
# Recompute the complete inventory. A partial list must not omit files.
RUN test -z "$(find . ! -type d ! -type f -print -quit)" \
    && find . -type f -printf '%P\0' | LC_ALL=C sort -z | xargs -0 sha256sum > /actual.sha256 \
    && test "$(sha256sum < /actual.sha256)" = "$(sha256sum < /inputs.sha256)"
FROM dart:3.14.4 AS runtime
FROM debian:bookworm-slim
# Connecting and cloning projects needs Git. Flutter is left out on purpose.
# compose/compose.flutter.yaml adds it as a separate container and puts this forwarder
# on the PATH.
RUN apt-get update && apt-get install -y --no-install-recommends git ca-certificates \
    && rm -rf /var/lib/apt/lists/* && mkdir -p /opt/flutter-remote/bin \
    && printf '%s\n' '#!/bin/sh' 'exec /app/bin/factory_server flutter-remote "$@"' > /opt/flutter-remote/bin/flutter \
    && chmod 0555 /opt/flutter-remote/bin/flutter
WORKDIR /app
COPY --from=directories --chown=10001:10001 /writable/ /
COPY --from=runtime --chmod=0555 /usr/lib/dart/bin/dartcliruntime /app/bin/factory_server
COPY --from=verified --chmod=0555 /app/lib/ /app/lib/
COPY --from=verified --chmod=0444 /app/factory-commit.txt /app/factory-commit.txt
COPY --from=verified --chmod=0444 /app/LICENSE /app/docs/THIRD_PARTY_NOTICES.md /app/
COPY --from=verified --chown=10001:10001 /app/config/ /app/config/
COPY --from=verified --chown=10001:10001 /app/campaigns/ /app/campaigns/
COPY --from=verified --chown=10001:10001 /app/factory/ /app/factory/
COPY --from=verified --chown=10001:10001 /app/apps/ apps/
ENV FACTORY_ROOT=/app FACTORY_STATE=/data FACTORY_RUNS=/reports FACTORY_PROJECTS=/projects
LABEL org.opencontainers.image.licenses="Apache-2.0"
USER 10001:10001
EXPOSE 8765
ENTRYPOINT ["/app/bin/factory_server"]
CMD ["serve", "--container"]
