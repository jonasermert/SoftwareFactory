# syntax=docker/dockerfile:1
ARG WEB_SOURCE=compiled
FROM --platform=$BUILDPLATFORM node:26-bookworm-slim AS compiled
WORKDIR /ui/apps/web
COPY apps/web/package*.json ./
RUN npm ci --no-audit --no-fund
COPY VERSION /ui/
COPY apps/factory_dashboard/assets/fonts/ ../factory_dashboard/assets/fonts/
COPY apps/web/ ./
ARG FACTORY_BUILD_SHA=
RUN npm run build

FROM scratch AS bundled
COPY apps/factory_dashboard/build/web/ /ui/apps/factory_dashboard/build/web/

FROM ${WEB_SOURCE} AS frontend

FROM python:3.12-slim AS dashboard
ARG FACTORY_BUILD_SHA=
ENV FACTORY_BUILD_SHA=${FACTORY_BUILD_SHA}
RUN apt-get update && apt-get install -y --no-install-recommends git ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY requirements-dev.txt .
RUN pip install --no-cache-dir -r requirements-dev.txt \
    && mkdir /data /reports && chown 10001:10001 /data
COPY scripts/ scripts/
COPY config/ config/
COPY factory/ factory/
COPY campaigns/ campaigns/
COPY --from=frontend /ui/apps/factory_dashboard/build/web/ apps/factory_dashboard/build/web/
RUN chmod -R a+rX /app
ENV FACTORY_STATE=/data FACTORY_RUNS=/reports PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
USER 10001:10001
EXPOSE 8765
CMD ["python", "-m", "scripts.docker_start"]
