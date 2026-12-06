# syntax=docker/dockerfile:1

# ---- Build stage: compile Tailwind CSS -------------------------------------
FROM node:24-slim AS styles

WORKDIR /build

COPY package.json package-lock.json ./
RUN npm ci

COPY tailwind.input.css template.html ./
RUN npx @tailwindcss/cli -i tailwind.input.css -o static/styles.css

# ---- Runtime stage: Python 3.12 stdlib only --------------------------------
FROM python:3.12-slim

ARG APP_VERSION=dev

LABEL org.opencontainers.image.title="gitops-demo" \
      org.opencontainers.image.description="Tiny GitOps demo app for doco-cd" \
      org.opencontainers.image.source="https://github.com/kimdre/doco-cd" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.version="$APP_VERSION"

ENV APP_VERSION=${APP_VERSION} \
    PORT=8080 \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN groupadd --gid 10001 app \
    && useradd --uid 10001 --gid 10001 --no-create-home --shell /usr/sbin/nologin app

WORKDIR /srv/app

COPY server.py template.html ./
COPY --from=styles /build/static ./static

USER 10001:10001
EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/healthz', timeout=2)"]

CMD ["python", "server.py"]
