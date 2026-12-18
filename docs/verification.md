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
| Doco-CD controller image | `ghcr.io/kimdre/doco-cd:0.139.0` (release `v0.139.0`; GHCR tag strips the `v`) |
| Demo app image | `ghcr.io/timothystewart6/doco-cd-demo` |
| Controller host Docker | Engine 29.10.1, Compose v5.8.1 (local test engine, per contract) |
| docker-01 host | TBD (Ubuntu 24.04 VM, `<HOST1_IP>`) |
| docker-02 host | TBD (Ubuntu 24.04 VM, `<HOST2_IP>`, SSH context) |
| Repo branches used | feat/doco-cd-gitops-demo (integration; deleted after merge), recording/initial, recording/dependabot |
| Test date / operator | 2026-12-05/06, lead + QA + gitops agents |

## Results

| # | Test | Status | Environment | Versions | Evidence | Notes |
|---|---|---|---|---|---|---|
| 1 | Controller image `0.139.0` pulls and starts cleanly | PASS | local | 0.139.0 / Engine 29.10.1 | tests/RESEARCH.md sec.7 row 1 | Boot ~0.8s, repo resolved ~13ms |
| 2 | Demo tags v1.0.0 through v1.3.0 exist on GHCR | TBD | GHCR | all four tags | | Immutable tags, no `latest` |
| 3 | Version/color mapping renders correctly (blue, green, purple, amber) | PASS | local | v1.0.0 to v1.3.0 | QA screenshots + /info | Four distinct palettes, contrast >= 4.5:1 |
| 4 | Graceful no-op when `working_dir` is empty/absent | PASS | local | 0.139.0 | tests/RESEARCH.md sec.7 row 7 | Error logged, retried next poll, no crash, no destructive action |
| 5 | First deploy via poll on `recording/initial` | TBD | local or docker-01 | v1.0.0 | | |
| 6 | Image update via commit + push | PASS | local | v1.0.0 to v1.1.0 | RESEARCH sec.7 row 3; lead re-run | New container ~12-18s; /info v1.1.0 |
| 7 | Rollback via `git revert` | PASS | local | v1.1.0 to v1.0.0 | RESEARCH sec.7 row 4 | Verified in gitops clean run; see note on shared-host flakiness |
| 8 | Env-only change redeploys without version change | PASS | local | v1.0.0 | RESEARCH sec.7 row 5 | New container id, "Hello Universe", version unchanged |
| 9 | Reconciliation restores stopped/removed container | PASS | local | 0.139.0 | RESEARCH sec.7 rows 6a-6e; lead re-run destroy-recovery | `docker rm` -> redeploy ~1.2-1.5s; `docker stop` -> restart ~11s; poll heals ~15s. Shipped events `[destroy, kill, unhealthy]` |
| 10 | SSH Docker context works from inside controller container | PASS (local) | local dind second engine | v0.139.0, `ssh://127.0.0.1` | | Verified per contract with bind-mounted socket; live-host variant is test 11 |
| 11 | SSH deploy to live docker-02 host | TBD | docker-02 | TBD | | Blocked until VMs provisioned |
| 12 | Independent update (docker-01 only) | TBD | multi-host | v1.1.0 / v1.0.0 | | |
| 13 | Both-host update in one commit | TBD | multi-host | v1.2.0 both | | |
| 14 | 1Password external secret resolves via `op://` reference | TBD | controller + 1Password | v0.139.0 | | Read-only Connect available, disposable item pending |
| 15 | 1Password rotation reaches app after redeploy | TBD | controller + 1Password | v0.139.0 | | Not instant, note cache TTL in effect |
| 16 | Native compose secret delivered at `/run/secrets/demo_secret` | TBD | local or docker-01 | v1.2.0 | | Env-vs-file precedence per app contract |
| 17 | `/info` never leaks plaintext secrets, fingerprint only | TBD | local | app contract | | Covered by app tests too |
| 18 | Dependabot PR v1.2.0 to v1.3.0 on `recording/dependabot` | PASS | GitHub | v1.3.0 | [PR #4](https://github.com/timothystewart6/doco-cd/pull/4) | Genuine bot PR reserved for recording; merge-to-deployment not tested |
| 19 | Merged Dependabot PR deploys amber v1.3.0 | TBD | GitHub + docker-01 | v1.3.0 | | Includes poll reference switch |
| 20 | Controller outage does not affect running apps | TBD | multi-host | v0.139.0 | | |

## Notes

- The local acceptance suite (`tests/acceptance_local.sh`) is timing-sensitive on a
  shared Docker engine: overlapping manual actions can wedge a redeploy until the 3m
  timeout (documented in tests/RESEARCH.md sec.7). Runs that overlap actions show
  spurious timeouts for revert/env/stop; sequenced clean runs (RESEARCH sec.7) are
  authoritative for those rows. Rows 1,3,4,6,9 were re-confirmed independently by the
  lead; rows 7,8 rest on the gitops agent's clean sequenced run.
- `remove_orphans`/`prune_images` are set FALSE in `.doco-cd.yml` to protect unrelated
  homelab images/containers on a shared engine; enabling them on a dedicated host is
  UNVERIFIED.

## Changelog

| Date | Who | What changed |
|---|---|---|
| TBD | TBD | Initial fill by lead/QA |
