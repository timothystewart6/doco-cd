# External Secrets

Keeping secrets out of Git is one of the biggest wins of this whole setup. This guide
covers 1Password (the featured provider for the demo), native Docker Compose secrets
as a contrast, and the other providers Doco-CD supports.

Tag legend: ✅ **VERIFIED** here, ⚠️ **NOT VERIFIED HERE** (documented upstream, not
tested in this repo yet).

## 1Password (featured)

Doco-CD has a first-class `1password` provider with two authentication variants.

### Service account variant

Direct API calls to 1Password. Set on the controller container:

| Variable | Purpose |
|---|---|
| `SECRET_PROVIDER` | `1password` |
| `SECRET_PROVIDER_ACCESS_TOKEN` | Service account token (or `..._TOKEN_FILE` for a mounted file) |

Notes from upstream: machine accounts only see vaults you granted at creation time,
and the default `Personal` vault is not accessible to them. Grant read access to your
demo vault explicitly.

### 1Password Connect variant

Connect Server is a self-hosted caching proxy (`op-connect-api` + `op-connect-sync`)
that serves secrets over HTTP. Useful for frequent deploys and to avoid API rate
limits. Set `SECRET_PROVIDER` to `1password` plus `SECRET_PROVIDER_CONNECT_HOST` and
`SECRET_PROVIDER_CONNECT_TOKEN` (or `..._TOKEN_FILE`). The Connect containers need
their own `1password-credentials.json`.

### Referencing secrets

Map env var names to secret references in the deployment config, then use normal
Compose interpolation:

```yaml
name: gitops-demo
external_secrets:
  DEMO_SECRET: "op://<vault>/<item>/<field>"
```

Reference syntax is `op://<vault>/<item>/[section/]<field>`. One-time passwords work
with `?attribute=otp` appended. 1Password does not support bulk fetching
(`external_secrets_paths`), so list each secret explicitly.

### Refresh and caching behavior

- Service account auth can enable client-side caching with
  `SECRET_PROVIDER_CACHE_ENABLED`, `SECRET_PROVIDER_CACHE_TTL` (default `5m`), and
  `SECRET_PROVIDER_CACHE_MAX_SIZE` (default `100`).
- Connect Server does its own caching, so client-side caching is disabled
  automatically in that mode.
- Either way, treat values as "refreshed on the next deployment that needs them",
  not live.

⚠️ **NOT VERIFIED HERE** live 1Password fetches in this repo. Upstream states 1Password
can add noticeable start time and memory overhead. This demo has read-only Connect
available and a disposable demo item reserved for the recording, but no live rotation
test has run yet. Results will land in [verification.md](verification.md).

### Rotation expectations

Rotating a secret in 1Password does **not** instantly change a running container.
Values are fetched at deployment time, so a rotation reaches the app only when the
next deployment occurs (and possibly later still if client-side caching is on).
There is no zero-downtime guarantee: recreating the container to pick up the new
value means a brief restart window. Plan rotations as "change in the vault, then
trigger a deploy", and expect a restart, not a hot swap.

## Native Docker Compose secrets

The demo also shows plain Compose secrets, no external provider involved, so you can
compare. Two shapes matter:

- **Env var secret.** `DEMO_SECRET` passed through `environment:`. Simple, but it
  shows up in `docker inspect` env output.
- **Environment-backed file secret.** A Compose `secrets:` entry with
  `environment: DEMO_SECRET` that Docker materializes as a file under
  `/run/secrets/` in the container. The demo app reads `DEMO_SECRET_FILE`
  (default `/run/secrets/demo_secret`) in this mode.

Demo app precedence: `DEMO_SECRET` env var **wins** over `DEMO_SECRET_FILE`. An empty
value counts as unset. The app only ever exposes a fingerprint of whichever secret is
active, never the plaintext.

✅ **VERIFIED** app-side precedence and fingerprint behavior are part of the app
contract and covered by app tests. The Compose wiring itself is exercised in the
recording segments, see the runbook.

### Remote delivery nuances

On remote (non-default context) deployments, upstream documents real limits for
secret delivery: environment-backed secrets are read from the **remote host's**
environment, and `file_path`-style secrets and inline `configs` are not delivered the
way they are locally or in Swarm. If a secret segment misbehaves on `docker-02`,
check whether the value source exists on that host before blaming Doco-CD.

⚠️ **NOT VERIFIED HERE** remote secret delivery on a live SSH host.

## Precedence rules

Two layers of precedence, easy to mix up:

1. **Doco-CD layer:** external secrets override variables from `.env` files or the
   deployment environment for Compose interpolation. If a name exists in both, the
   provider wins.
2. **App layer:** for the demo app specifically, `DEMO_SECRET` beats
   `DEMO_SECRET_FILE`, and empty means unset.

## Other supported providers

| Provider | Notes | Tested here |
|---|---|---|
| 1Password | Featured in this demo, service account or Connect | ⚠️ mechanics only, live test pending |
| Bitwarden Secrets Manager | UUID-based references in `external_secrets` | No |
| Bitwarden Vault / Vaultwarden | Self-hosted vault API | No |
| OpenBao | HashiCorp Vault fork | ⚠️ provider mechanics validated against a **local** OpenBao instance during research only |
| Infisical | Hosted or self-hosted | No |
| AWS Secrets Manager | Cloud provider | No |
| Azure Key Vault | Cloud provider | No |

Only the 1Password wiring and the provider mechanics via a local OpenBao instance got
any testing. Everything else is documented upstream and untested here. See each
provider page in the [upstream External Secrets docs](https://github.com/kimdre/doco-cd/wiki/External-Secrets)
for setup details.

Also available upstream: [SOPS encryption](https://github.com/kimdre/doco-cd/wiki/Encryption)
for values encrypted directly in the repo, and a generic webhook provider. Neither is
used in this demo.
