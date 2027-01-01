# Workplace for the agent, its checks and the gateway. Flutter comes from the
# image that compose/compose.flutter.yaml builds.
FROM softwarefactory-flutter:3.50.4
ARG TARGETARCH
ARG CLAUDE_VERSION=2.1.358
USER root
RUN case "$TARGETARCH" in \
      amd64) name=x64 sum=hJzq7K+oWwLZAe6VlpCAvk2WE3ZQKybzSveBE3a+9VD5ICQHkoc+J5wu1aiabJuTafMImHES9i9CQYI6LfF1KA== ;; \
      arm64) name=arm64 sum=Ygp6cwBQruDgABJMGuNqU9vzBke06TY2XnS6TWr+7LgQfiKSBwqrrTFmKCICdVQRZIw1+Z8OToxAMqvUq+caEg== ;; \
      *) exit 1 ;; \
    esac \
    && curl -fsSL -o /tmp/claude.tgz "https://registry.npmjs.org/@anthropic-ai/claude-code-linux-$name/-/claude-code-linux-$name-$CLAUDE_VERSION.tgz" \
    && test "$(openssl dgst -sha512 -binary /tmp/claude.tgz | base64 -w0)" = "$sum" \
    && mkdir /opt/claude && tar -xzf /tmp/claude.tgz -C /opt/claude --strip-components=1 \
    && rm /tmp/claude.tgz && chmod -R a+rX /opt/claude \
    && ln -s "$(find /opt/claude -name claude -type f | head -1)" /usr/local/bin/claude \
    && test -x /usr/local/bin/claude \
    && mkdir -p /job /control /work && chown 10001:10001 /job /control /work
COPY infrastructure/agent/gateway.dart infrastructure/agent/worker.dart /opt/agent/
ENV HOME=/work/home PUB_CACHE=/work/packages \
    DISABLE_AUTOUPDATER=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
    ANTHROPIC_DEFAULT_HAIKU_MODEL=claude-opus-5-6
USER 10001:10001
WORKDIR /work
ENTRYPOINT ["dart", "/opt/agent/worker.dart"]
