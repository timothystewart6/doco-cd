# Doco-CD GitOps Demo: Architecture and Shared Contracts

This document is the shared engineering contract for the `doco-cd` demo project
(Techno Tim YouTube video). Upstream project: https://github.com/kimdre/doco-cd.
We are a demonstration project, not an official distribution or fork.

## Pinned versions (tested)

- Doco-CD controller image: `ghcr.io/kimdre/doco-cd:0.139.0` (current stable, released 2026-11-30).
- Compose file spec: native Docker Compose v2 (`compose.yaml`), no custom DSL.
- Demo app runtime: Python 3.12, Tailwind CSS 4.3.x compiled at build time.
- Tested locally: Docker Engine 29.10.1, Docker Compose v5.8.1.

## Repository layout

```
.github/workflows/ci.yml          app tests + compose config validation
.github/workflows/publish-images.yml  multi-arch GHCR publish on tags
.github/dependabot.yml            docker-compose ecosystem, directory /deployments/docker-01
app/                              gitops-demo application (source, Dockerfile, tests)
bootstrap/                        Doco-CD controller compose, poll.yaml, host prep, .env.example
deployments/docker-01/compose.yaml   native compose for host one
deployments/docker-02/compose.yaml   native compose for host two
.doco-cd.yml                      root deployment configuration (both Docker contexts)
examples/single-host/             self-contained minimal quick start
examples/multi-host/              contexts + multi-host reference
examples/secrets/env-var/         DEMO_SECRET via plain service environment
examples/secrets/native-compose-secret/  environment-backed native Compose secret under /run/secrets
tests/                            acceptance scripts, local second-engine helper, research notes
docs/                             user docs, FAQ, verification evidence, recording runbook
images/                           sanitized application screenshots
README.md
```

## Deployment model (approved)

- One central Doco-CD controller on the local Docker Engine (controller host).
- Two independent downstream targets: `docker-01` and `docker-02`, each a separate
  native Compose file under `deployments/<host>/compose.yaml`.
- Image versions are written **directly** into each Compose file (e.g.
  `image: ghcr.io/timothystewart6/doco-cd-demo:v1.0.0`). No tag indirection via
  deployment configuration. Changes demonstrated by editing ordinary Compose files.
- Per-host literal values live in each Compose file:
  - `DOCKER_HOST_NAME: docker-01` / `docker-02`
  - `WELCOME_MESSAGE: Hello World` (changed to `Hello Universe` during the demo)
  - `DEMO_SECRET` / native Compose secret for the secrets segment
- Root `.doco-cd.yml` defines exactly two deployments named `gitops-demo`
  (same project name is allowed because contexts are different):
  - one with `context: docker-01`, `working_dir: deployments/docker-01`
  - one with `context: docker-02`, `working_dir: deployments/docker-02`
- `docker-01` uses the default context (local engine socket). `docker-02` uses an
  SSH Docker context `ssh://...` (SSH transport is the demonstrated remote transport).
- Discovery is explicit (no auto-discovery) so bootstrap, examples, tests, and app
  files are never deployed accidentally.
- **Must verify against v0.139.0:** graceful no-op when `working_dir` or `compose_files`
  are absent/empty (needed for the clean recording state), and that `die`/`stop`
  reconciliation events restore a removed container without a Git change.

## Version / color mapping (approved, deterministic)

| Version | Color family | Notes |
|---|---|---|
| v1.0.0 | Blue | first deploy + rollback target |
| v1.1.0 | Green | manual image update |
| v1.2.0 | Purple | multi-host + secrets |
| v1.3.0 | Amber | Dependabot PR |

Explicit stable mapping table; deterministic hash fallback for any other version.
Same mapping in app, docs, screenshots, runbook.

## App contracts (gitops-demo)

- Runtime: Python 3.12 stdlib `http.server`, zero runtime pip dependencies.
- Port 8080, non-root user in image. Multi-stage Docker build:
  node build stage compiles Tailwind, slim Python runtime stage.
- Endpoints:
  - `GET /` rendered HTML UI
  - `GET /healthz` 200 `ok`
  - `GET /info` JSON with ONLY: `version`, `docker_host_name`, `container_hostname`,
    `container_ip`, `started_at`, `secret_fingerprint`. Never raw env or plaintext secrets.
- Env vars:
  - `WELCOME_MESSAGE` (default `Hello World`)
  - `DOCKER_HOST_NAME` (default `docker-01`; explicitly set per host)
  - `DEMO_SECRET` (env var secret)
  - `DEMO_SECRET_FILE` (default `/run/secrets/demo_secret`)
  - Precedence: `DEMO_SECRET` env wins over `DEMO_SECRET_FILE`. Empty = unset.
- Secret handling: never render/log/return plaintext. Fingerprint = `sha256:<first 12 hex>`.
  Unconfigured state shown unobtrusively. Disposable random secrets only.
- Startup timestamp captured once at process start (ISO-8601 UTC).
- Hostname/IP from the running environment (`socket.gethostname()` /
  `socket.gethostbyname(socket.gethostname())`). No Docker socket access.
- `Cache-Control: no-store` on all responses.
- Tailwind 4.3.x compiled at build time, locally bundled CSS/JS/icons. System fonts.
  Lucide-style inline SVG icons. `prefers-reduced-motion` respected.
- No "Powered by" footer, no promotional copy, no fake health/deploy indicators.
- UI hierarchy: app name -> version -> welcome message -> docker host identity ->
  runtime info cards (container hostname, IP, started at, secret fingerprint).

## CI / release contracts

- `ci.yml`: app tests + `docker compose config` validation on PR/push.
- `publish-images.yml`: on `v*` tags buildx `linux/amd64,linux/arm64`, push
  `ghcr.io/timothystewart6/doco-cd-demo:<tag>`, OCI labels, `GITHUB_TOKEN`
  permissions `contents: read, packages: write`. No `latest` used for demos.
- Candidate builds `v1.0.0-rc.1` etc. during review; immutable `v1.0.0`, `v1.1.0`,
  `v1.2.0` after acceptance; `v1.3.0` coordinated with the Dependabot PR.
- Dependabot: `docker-compose` ecosystem, `directory: /deployments/docker-01`,
  `target-branch: recording/dependabot`, demo image only. It will NOT touch the
  controller image or Doco-CD release pin.

## Branch structure

- `main` is the complete reference project, including source, tests and documentation.
- Numbered `recording/03-introduction` through `recording/09-dependabot` are minimal section checkpoints. See [the recording runbook](recording/runbook.md) for their contents and starting states.
- `recording/initial` is a legacy clean-start branch. `recording/dependabot` remains the actual Dependabot target; the numbered final checkpoint points its poll configuration at that target to preserve the existing bot PR.
- Start a new take from a checkpoint on a fresh branch; never force-push shared history.

## Environment notes (local dev/testing)

- Local Docker is the primary test engine (`docker-01`, default context).
- Second engine for testing: a disposable Docker-in-Docker container via a
  bind-mounted socket; SSH transport validated with a `ssh://127.0.0.1` context.
  See `tests/` helpers. Never run destructive commands against unrelated containers.
- Demo hosts `docker-01`/`docker-02.local.techtronic.us` are externally provisioned
  Ubuntu 24.04 VMs; Docker Engine will be installed separately. Live multi-host tests
  run there once available.
- 1Password Connect is available read-only; a dedicated disposable demo item will
  be provided by the owner for live rotation tests. Local OpenBao may validate
  provider mechanics but does not replace the live 1Password acceptance test.
