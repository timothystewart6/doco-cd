# gitops-demo

Tiny Python 3.12 stdlib HTTP app used as the workload in the doco-cd GitOps
demo. No runtime pip dependencies and no Docker socket access.

## Endpoints

- `GET /` rendered UI (Tailwind CSS 4.3.x, compiled at build time)
- `GET /healthz` 200 `ok`
- `GET /info` JSON with exactly `version`, `docker_host_name`,
  `container_hostname`, `container_ip`, `started_at`, `secret_fingerprint`

All responses send `Cache-Control: no-store`.

## Environment

| Variable | Default | Notes |
|---|---|---|
| `WELCOME_MESSAGE` | `Hello World` | Large headline in the UI |
| `DOCKER_HOST_NAME` | `docker-01` | Set literally per deployment host |
| `DEMO_SECRET` | unset | Env secret; wins over the file |
| `DEMO_SECRET_FILE` | `/run/secrets/demo_secret` | Native Compose secret path |
| `APP_VERSION` | `dev` | Baked at image build via Docker ARG |
| `PORT` | `8080` | Listen port |

Empty values count as unset. The secret is only ever shown as a
`sha256:<first 12 hex>` fingerprint, never in plaintext.

## Version palettes

Stable table: `v1.0.0` blue, `v1.1.0` green, `v1.2.0` purple, `v1.3.0` amber.
Any other version gets a deterministic hash-based palette. The palette drives
the full-viewport gradient background.

## Build and run

```sh
npm install
npm run build                 # compiles static/styles.css
docker build -f Dockerfile --build-arg APP_VERSION=v1.0.0 -t gitops-demo:v1.0.0 .
docker run --rm -p 8080:8080 gitops-demo:v1.0.0
```

Local dev with overrides:

```sh
docker compose -f compose.dev.yaml up --build
```

## Tests

```sh
docker run --rm -v "$PWD:/srv/app:ro" -w /srv/app python:3.12-slim \
  sh -c "pip install pytest && python -m pytest tests/ -v"
```
