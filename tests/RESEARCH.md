# Doco-CD v0.139.0 - research + empirical verification

Owner: DOCKER / GITOPS / SECRETS. Upstream pinned release: `kimdre/doco-cd`
v0.139.0 (tag `v0.139.0`, HEAD `0c7b005`), source clone at `/tmp/doco-src-139`
and wiki under `/tmp/doco-src-139/wiki/docs`.

Every claim below is marked **[VERIFIED]** (produced by running a real local
controller on this host), **[DOC]** (from the pinned wiki/source), or
**[UNVERIFIED]** (not yet reproduced here).

---

## 1. Deployment config (`.doco-cd.yml`) schema

Exact v0.139.0 fields and defaults from `internal/config/deploy/deploy.go`
(the schema JSON is generated from these Go types by `cmd/deploy-schema`):

| field | type | default (v0.139.0) | notes |
|---|---|---|---|
| `name` | string | (required) | Compose project / stack name; unique per Docker context |
| `source` | string | `git` | `git` or `oci` |
| `version` | string | `doco.v1` | OCI artifact layout version |
| `repository_url` | string | `` | clone from another repo |
| `webhook_filter` | string | `` | regex whitelist for webhook payload refs |
| `reference` | string | `` | branch/tag/sha; polls use their own `reference` |
| `working_dir` | string | `.` | relative to source root |
| `context` | string | `` | empty -> DEFAULT Docker context [VERIFIED] |
| `compose_files` | []string | `[compose.yaml, compose.yml, docker-compose.yml, docker-compose.yaml]` | |
| `environment` | map[string]string | - | compose interpolation env |
| `env_files` | []string | `[.env]` | compose-go dotenv parsing |
| `remove_orphans` | bool | **`true`** | removes containers of services no longer defined |
| `prune_images` | bool | **`true`** | removes images no longer used by any service |
| `swarm` | object | auto-detect | |
| `wait_running_jobs` | bool | `true` | |
| `force_recreate` | bool | `false` | |
| `force_image_pull` | bool | `false` | |
| `timeout` | duration | `3m` | max deployment time |
| `build` | object | - | `args`, `force_image_pull`, `quiet`, `no_cache` |
| `git_depth` | int | `0` | shallow-clone depth; 0 = global |
| `destroy` | bool\|object | `enabled:false, remove_volumes:true, remove_images:true` | destructive |
| `profiles` | []string | `[]` | compose profiles |
| `external_secrets` | map | - | env var -> provider ref |
| `external_secrets_files` | []string | `[]` | YAML file(s) of secret refs |
| `external_secrets_paths` | [] | `[]` | bulk fetch below a provider path |
| `auto_discovery` | bool\|object | off | we keep it OFF (explicit discovery) |
| `retry` | object | unlimited retries, no delay | `limit` 0 disables auto-retry |
| `pause` | bool | `false` | freeze updates |
| `reconciliation` | bool\|object | `enabled:true, events:["unhealthy"], restart_timeout:10s, restart_signal:"", restart_limit:5, restart_window:5m` | |

Supported reconciliation events (v0.139.0, standalone): `die`, `destroy`,
`update` (swarm), `stop`, `kill`, `oom`, `unhealthy`; `remove`/`delete` are
aliases for `destroy` (normalized in `deploy.reconciliation.go`).

**`x-doco-cd-version` metadata**: present at the top level of the published
schema. The live URL `https://doco.cd/latest/schemas/deploy.schema.json`
currently serves `x-doco-cd-version: v0.140.0` ([VERIFIED] on this host - it is
generated from `git describe`, so the pinned v0.139.0 schema differs). To get
the exact v0.139.0 schema: run `go run ./cmd/deploy-schema` at the v0.139.0 tag
(no Go toolchain installed on this host, source read instead). The published
`$id` is `https://doco.cd/latest/schemas/deploy.schema.json`; the upstream
example headers reference the same live URL.

## 2. Poll settings (local git)

- `POLL_CONFIG` / `POLL_CONFIG_FILE` hold a YAML list. Fields: `source`
  (`git`/`oci`), `url`, `reference` (default `refs/heads/main`), `interval`
  (min 10s; int seconds, numeric string, or Go duration), `schedule` (cron,
  mutually exclusive with interval), `run_once`, `watch`, `deployments` (inline
  `.doco-cd.yml` shape that takes precedence over the repo file).
- **Local filesystem polling**: `url: /local-repos/my-app` (or `file://...`),
  repo must be mounted read-only into the container; doco-cd clones it into its
  own artifact storage and never writes to the source. Both normal and bare
  repos work. `watch: true` (default) triggers immediately on new commits -
  this is why our tests converge in ~1s, not one poll interval. [VERIFIED]
- Shallow clones are ignored for local repos; no commit status is posted for
  local URLs (there is no SCM). [DOC]

## 3. Git settings

- Transports: HTTP(S), SSH, native `git://` (anonymous; no auth, port 9418),
  local filesystem. [DOC]
- `GIT_ACCESS_TOKEN` (or `_FILE`) is REQUIRED to have `GIT_AUTH_DOMAINS` set
  with at least one matching host, otherwise doco-cd refuses to start. Token
  only goes to hosts listed. `GIT_ACCESS_TOKEN_USER` default `oauth2`. [DOC +
  boot verified]
- `GIT_AUTH_DOMAINS` supports exact and `*.example.com` wildcard entries, per
  entry `git_access_token`/`ssh_private_key`(+passphrase)/`github_app_*`.
- `GIT_COMMIT_STATUS=true` reports deployment status back to the forge
  (default off). Provider auto-detected from hostname; override with
  `GIT_SCM_PROVIDER`. [DOC]
- `SSH_PRIVATE_KEY`/`SSH_PRIVATE_KEY_FILE` for SSH clone URLs. [DOC]

## 4. Docker contexts

- Transports supported inside the (bundled ssh client) image: TCP
  (`tcp://host:2376`), TCP+TLS, SSH (`ssh://user@host`). [DOC + sshd reachable
  on this host verified, see section 8]
- Controller needs `~/.docker:/root/.docker:ro` (context store incl. metadata)
  and `~/.ssh:/root/.ssh:ro` (keys + `known_hosts`). Permissions must be
  readable by root in the container (chmod guidance in the wiki). [DOC]
- **Do not set `DOCKER_HOST` when using contexts** - it overrides the context
  resolution. Our bootstrap does NOT set `DOCKER_HOST`. [DOC]
- SSH key: passphrase-free, public key in remote `authorized_keys`, ed25519
  recommended. Verify from inside the controller:
  `docker exec doco-cd ssh -l <user> -T -- <host> docker system dial-stdio`.
  [DOC; command staged - [UNVERIFIED] on this host]
- Configs/secrets with `file:` source fail on remote contexts (path resolved on
  doco-cd host, then mounted by the remote daemon); use inline `content:` or
  `environment:`-backed secrets. [DOC, and the reason our native-secret example
  uses `environment:`]

## 5. External secrets

Provider names for `SECRET_PROVIDER`: `1password`, `1password` via Connect,
`bitwarden-secrets-manager`, `bitwarden-vault` (Bitwarden Vault/Vaultwarden),
`openbao`, `infisical`, `aws-secretsmanager`, `azure-keyvault`. [DOC]

- **1Password (service account)**: `SECRET_PROVIDER=1password`,
  `SECRET_PROVIDER_ACCESS_TOKEN[=_FILE]`, syntax `op://<vault>/<item>/<field>`
  (`?attribute=otp` for OTP). No `external_secrets_paths` (fails). Client-side
  caching: `SECRET_PROVIDER_CACHE_ENABLED/-TTL/-MAX_SIZE`. [DOC]
- **1Password Connect**: `SECRET_PROVIDER_CONNECT_HOST`,
  `SECRET_PROVIDER_CONNECT_TOKEN[=_FILE]`; same `op://` refs; caching
  auto-disabled (Connect caches). Token only reads vaults granted to it. [DOC]
  Live acceptance is owned by the lead - [UNVERIFIED] here.
- **OpenBao**: `SECRET_PROVIDER=openbao`, `SECRET_PROVIDER_SITE_URL`,
  `SECRET_PROVIDER_ACCESS_TOKEN[=_FILE]`, refs `kv:[ns:]engine:name:key`,
  `pki:...`, `pki-role:...`. `external_secrets_paths` supported. [DOC]
- Others (Bitwarden/Vaultwarden, Infisical, AWS, Azure) documented in the wiki;
  each names the same env-var mechanics. [DOC]
- External secrets have HIGHER priority than `.env`/environment values and are
  delivered through compose interpolation - a secret only reaches a container
  if the compose file references the variable. [DOC]

## 6. Migrating from Docker Compose / limitations / security

- Project identity: use the existing compose project name as `name`; pin named
  volumes with `name:` if the project name changes; move data off relative bind
  mounts (doco-cd deploys each revision from its own copy). `docker compose
  down` without `-v` when the project name changes. [DOC]
- Known limitations: project renames are not possible (no label updates in
  Docker); no shell environment for pre/post scripts (use init/sidecar/
  lifecycle hooks); native compose `jobs:` (Compose >= 5.8.0) are not
  scheduled. [DOC]
- Security: recommended not to expose the API/metrics endpoints; GIT token
  domain scoping; webhooks off unless `WEBHOOK_SECRET` set; SOPS for encrypted
  files; git clone over plain `http`/`git://` has transport-integrity risk.
  [DOC]

---

## 7. Empirical verification (real controller, this host)

Environment: Docker Engine 29.10.1, Compose v5.8.1; host runs homelab
containers (plex, radarr, paseo agents) that were never touched. All throwaway
artifacts used `doco-*` / `gitops-demo-*` prefixes and were removed.

### Image tag finding (contract deviation)
`ghcr.io/kimdre/doco-cd:v0.139.0` does NOT exist on GHCR. The real tag is
`ghcr.io/kimdre/doco-cd:0.139.0` (no `v`) - the upstream publish workflow sets
`APP_VERSION=${GITHUB_REF#refs/tags/v}` (verified in
`.github/workflows/build.yaml`; `docker manifest inspect` + pull). The
container itself reports `version: v0.139.0`. **bootstrap/compose.yaml pins the
real pullable tag `:0.139.0` and documents this.** Architecture.md says
`v0.139.0`; flag to the lead.

### Results

| # | scenario | result | timing |
|---|---|---|---|
| 1 | controller boots, polls local git repo, logs successful access | **PASS** | boot ~0.8s; repo resolved ~13ms, deployed `gitops-demo` |
| 2 | compose file deploys a container | **PASS** | container healthy; `/info` version=v1.0.0 |
| 3 | image tag v1.0.0 -> v1.1.0, commit | **PASS** | new container ~12.5s after commit; /info v1.1.0; job elapsed ~19s (includes healthy wait) |
| 4 | git revert of the bump | **PASS** | new container ~12.5s; v1.0.0 restored |
| 5 | `WELCOME_MESSAGE` env change | **PASS** | new container id ~12.4s; UI showed "Hello Universe" |
| 6a | `docker rm -f` managed container, no git change | **PASS (critical)** | **~1.2-1.5s** recovery; `kill` event -> restart fails (marked for removal) -> **fallback redeploy**, new container, healthy, v1.0.0 |
| 6b | `docker stop` (SIGTERM ignored -> SIGKILL) | **PASS** | `kill` event -> RESTART same container, ~11s (dominated by the 10s SIGTERM wait) |
| 6c | `docker stop` then `docker rm` (events=[destroy] only) | **PASS (critical)** | `destroy` event -> **redeploy new container ~1.2s** |
| 6d | NO events (default `["unhealthy"]`) + `docker stop` | **restored by POLL drift** | ~15s (next poll tick) - change detection reports `replicas mismatch want 1 got 0` and redeploys |
| 6e | Docker restart policy | manually stopped container is NOT auto-restarted (RestartCount=0) - the restore in 6b/6d came from doco-cd, not Docker | - |
| 7 | empty/missing `working_dir` or missing compose file | **PASS (graceful no-op)** | error logged `could not find compose file ...`, job completed with errors, retried next poll, NO crash, NO destructive action, other project untouched |

**Reconciliation takeaway (for .doco-cd.yml):** `destroy` + `kill` are the two
really load-bearing events for the demo (docker rm / docker stop). I originally
shipped `[stop, die, kill, destroy, unhealthy]`, but a full clean acceptance
run exposed a real problem: `die`/`stop` also fire on every NORMAL git-driven
redeploy (old container is stopped/killed), and the resulting reconciliation
raced the ongoing update, wedging the NEXT commit behind the 3m deployment
timeout (revert and env-change scenarios failed in that run). The final
deliverable uses **`events: [destroy, kill, unhealthy]`** - recovery for the
two demo actions plus health failures, without interfering with ordinary
updates. `die`/`stop` remain available (verified to fire) but are documented as
risky on a long-running server (matches the upstream deployments-repo example
which uses only `[unhealthy]`). Even with reconciliation off, polling heals a
stopped/removed container at the next poll, so the demo is robust either way;
events just make it near-instant.

`remove_orphans` default is TRUE and `prune_images` default is TRUE in
v0.139.0. On this shared host I set BOTH **false** in the root config (safe
choice, documented in .doco-cd.yml). **Not empirically exercised** - mark
[UNVERIFIED] for enabling either on a shared engine.

Non-obvious behavior observed (overlapping manual interference): rapidly
issuing `docker stop`/`rm` while a reconciliation redeploy is in flight can
wedge the deployment in "waiting for services to start" until the 3m timeout,
after which the failed-deploy retry converges. Single sequenced actions behave
cleanly. Worth a note in the demo runbook: let a reconciliation finish before
the next manual action.

## 8. Context transport status

- Default context (socket): fully **VERIFIED** end-to-end (all of section 7 ran
  on it).
- SSH transport: this host has sshd on :22; `automation@127.0.0.1` authorizes
  `~/.ssh/automation_ed25519` ([VERIFIED] passwordless). The `ssh://` context
  mechanics (bundled ssh + mounted ~/.ssh) are **documented** and the dind
  second-engine path is staged in `tests/second-engine.sh`; the full
  deploy-through-ssh:// context run is **[UNVERIFIED]** here - it should run
  against the real demo VM `docker-02.local.techtronic.us` (or via the dind
  helper) before claiming acceptance.

## 9. UNVERIFIED list (needs QA / lead)

- docker-02 SSH-context end-to-end deploy (transport reachable, full run
  staged: `tests/second-engine.sh` + `tests/scenario_multi_host.sh`).
- OpenBao external-secret mechanics run (script staged:
  `tests/scenario_secrets.sh`).
- Native Compose secret over the remote context (compose snippet present,
  file-source limitation is [DOC], environment-backed approach not yet run).
- 1Password / 1Password Connect live rotation test (lead owns).
- `remove_orphans` / `prune_images` on a shared engine.
- `unhealthy`-event restart end-to-end timing (only startup-unhealthy path
  observed so far).

Everything else in section 7 was observed live on this host with measured
timing and is safe to cite in the demo runbook.
