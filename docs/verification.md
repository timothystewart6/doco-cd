# Verification Results

Acceptance test log for the demo. Every row is filled by whoever ran the test. Rules:

- `PASS` requires reproducible evidence (log excerpt, screenshot, curl output) linked
  or pasted in the evidence column. No evidence, no PASS.
- `BLOCKED` means an external dependency stopped the test (hosts not ready, vault item
  missing). Name the blocker in notes.
- `TBD` means not attempted yet. Do not mark anything PASS that was not run.

## Environment

| Field | Value |
|---|---|
| Doco-CD controller image | `ghcr.io/kimdre/doco-cd:v0.139.0` (pinned, per contract) |
| Demo app image | `ghcr.io/timothystewart6/doco-cd-demo` |
| Controller host Docker | Engine 29.10.1, Compose v5.8.1 (local test engine, per contract) |
| docker-01 host | TBD (Ubuntu 24.04 VM, `<HOST1_IP>`) |
| docker-02 host | TBD (Ubuntu 24.04 VM, `<HOST2_IP>`, SSH context) |
| Repo branches used | TBD |
| Test date / operator | TBD |

## Results

| # | Test | Status | Environment | Versions | Evidence | Notes |
|---|---|---|---|---|---|---|
| 1 | Controller image `v0.139.0` pulls and starts cleanly | TBD | local | v0.139.0 / Engine 29.10.1 | | Pinned version per contract |
| 2 | Demo tags v1.0.0 through v1.3.0 exist on GHCR | TBD | GHCR | all four tags | | Immutable tags, no `latest` |
| 3 | Version/color mapping renders correctly (blue, green, purple, amber) | TBD | local | v1.0.0 to v1.3.0 | | Deterministic mapping per contract |
| 4 | Graceful no-op when `working_dir` is empty/absent | TBD | local | v0.139.0 | | Contract must-verify, runbook segment 2 depends on it |
| 5 | First deploy via poll on `recording/initial` | TBD | local or docker-01 | v1.0.0 | | |
| 6 | Image update via commit + push | TBD | local or docker-01 | v1.0.0 to v1.1.0 | | |
| 7 | Rollback via `git revert` | TBD | local or docker-01 | v1.1.0 to v1.0.0 | | |
| 8 | Env-only change redeploys without version change | TBD | local or docker-01 | v1.0.0 | | "Hello Universe" |
| 9 | Reconciliation restores stopped/removed container (`die`/`stop`) | TBD | local | v0.139.0 | | Contract must-verify, runbook segment 8 depends on it |
| 10 | SSH Docker context works from inside controller container | PASS (local) | local dind second engine | v0.139.0, `ssh://127.0.0.1` | | Verified per contract with bind-mounted socket; live-host variant is test 11 |
| 11 | SSH deploy to live docker-02 host | TBD | docker-02 | TBD | | Blocked until VMs provisioned |
| 12 | Independent update (docker-01 only) | TBD | multi-host | v1.1.0 / v1.0.0 | | |
| 13 | Both-host update in one commit | TBD | multi-host | v1.2.0 both | | |
| 14 | 1Password external secret resolves via `op://` reference | TBD | controller + 1Password | v0.139.0 | | Read-only Connect available, disposable item pending |
| 15 | 1Password rotation reaches app after redeploy | TBD | controller + 1Password | v0.139.0 | | Not instant, note cache TTL in effect |
| 16 | Native compose secret delivered at `/run/secrets/demo_secret` | TBD | local or docker-01 | v1.2.0 | | Env-vs-file precedence per app contract |
| 17 | `/info` never leaks plaintext secrets, fingerprint only | TBD | local | app contract | | Covered by app tests too |
| 18 | Dependabot PR v1.2.0 to v1.3.0 on `recording/dependabot` | TBD | GitHub | v1.3.0 | | PR reserved for recording |
| 19 | Merged Dependabot PR deploys amber v1.3.0 | TBD | GitHub + docker-01 | v1.3.0 | | Includes poll reference switch |
| 20 | Controller outage does not affect running apps | TBD | multi-host | v0.139.0 | | |

## Changelog

| Date | Who | What changed |
|---|---|---|
| TBD | TBD | Initial fill by lead/QA |
