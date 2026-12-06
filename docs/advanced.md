# Advanced Guide

Everything past the [quickstart](quickstart.md). Each section is tagged so you know
what we actually ran here versus what upstream documents but we have not tested in
this repo yet.

Tag legend:

- ✅ **VERIFIED** tested in this repo against Doco-CD v0.139.0 per
  [architecture.md](architecture.md).
- ⚠️ **NOT VERIFIED HERE** documented upstream capability we have not run in this
  repo. Treat the [upstream docs](https://github.com/kimdre/doco-cd/wiki) as the
  source of truth for these.

## Bootstrap config

The controller itself runs from a Compose file plus a poll config. In this repo the
pieces live under `bootstrap/`: the controller compose file, `poll.yaml`, a host prep
script, and a `.env.example`.

The two things that define a controller are:

1. **How it finds repos.** Either `POLL_CONFIG` / `POLL_CONFIG_FILE` (polling) or
   `WEBHOOK_SECRET` (webhooks). Both can run at the same time, and you can mix them
   per repo.
2. **What it can reach.** The Docker socket for the local engine, plus optional
   mounts for Docker contexts and SSH keys if you manage remote hosts. See
   [multi-host.md](multi-host.md).

✅ **VERIFIED** poll-based bootstrap on the local engine with
`ghcr.io/kimdre/doco-cd:0.139.0` on Docker Engine 29.10.1 / Compose v5.8.1.

⚠️ **NOT VERIFIED HERE** the upstream self-updating bootstrap flow
(`bootstrap.sh`, Option A in upstream Getting Started). This demo runs the controller
standalone on purpose so recording does not depend on Doco-CD updating itself.

## Git authentication and polling

Doco-CD clones over HTTPS, SSH, native `git://`, or a local filesystem path. HTTPS and
SSH are the sensible choices for remote repos.

Key auth settings on the controller container:

- `GIT_ACCESS_TOKEN` (or `GIT_ACCESS_TOKEN_FILE`) for HTTPS.
- `SSH_PRIVATE_KEY` / `SSH_PRIVATE_KEY_FILE` for SSH remotes.
- `GIT_AUTH_DOMAINS` to scope which hosts receive your HTTP credentials. Since
  v0.130.0 upstream refuses to start with a global token and no domain scope, so if
  you see a startup error about scopes, that is why.
- `SSH_KNOWN_HOSTS_FILE` for operator-managed host keys.

Poll config entries support `url`, `reference` (branch/tag, defaults to
`refs/heads/main`), `interval` (min 10s, Go duration strings OK), or `schedule` (cron).
Polling needs no inbound connectivity, which is exactly why this demo uses it. A
webhook alternative exists via `WEBHOOK_SECRET` and the upstream webhook setup docs if
your controller is reachable.

✅ **VERIFIED** anonymous HTTPS polling of a public demo repo.

⚠️ **NOT VERIFIED HERE** private repo auth (token or SSH), webhook triggers, and
`schedule`-based polling in this repo.

## Application discovery boundaries

Doco-CD only deploys what your `.doco-cd.yml` tells it to. Two modes:

- **Explicit (this demo).** Each deployment names its `working_dir` and optionally
  `compose_files`. Nothing else in the repo gets touched. That is deliberate, so the
  controller never accidentally deploys `app/`, `bootstrap/`, `examples/`, or tests.
- **Auto-discovery.** `auto_discovery: true` scans `working_dir` subdirectories for
  compose files and deploys each as a project. Optional `delete: true` removes
  projects that disappear from the directory. Useful for "stacks as folders" repos,
  riskier when the repo holds more than deployments.

⚠️ **NOT VERIFIED HERE** auto-discovery and the `delete` behavior. This demo sticks to
explicit discovery per the architecture contract.

## Native Compose deployment

There is no custom DSL. Your repo holds standard Docker Compose v2 files
(`compose.yaml` by default, or list `compose_files`). Doco-CD pulls the repo revision
and applies it much like `docker compose up -d`, resolving external secrets and
encryption first if configured.

Per-host values (host name, welcome message, image tag) are written directly into
each `deployments/<host>/compose.yaml`. Changing behavior means editing a normal
compose file and pushing.

✅ **VERIFIED** native compose deploy of `gitops-demo` on the local engine.

## Version updates and Git reverts

Update flow: edit the `image:` line in the compose file, commit, push. The next poll
notices the change, pulls the new image, and recreates the affected container.

Revert flow: `git revert <commit>` (or roll the tag back by hand), push, and Doco-CD
restores the previous desired state. Same mechanism, so rollback is identical to a
forward update.

In this demo the version-to-color mapping makes both directions visible on screen:
v1.0.0 blue, v1.1.0 green, v1.2.0 purple, v1.3.0 amber.

✅ **VERIFIED** mapping and images published to
`ghcr.io/timothystewart6/doco-cd-demo`. The update/revert cycle itself is exercised in
the recording, results in [verification.md](verification.md).

## Reconciliation

Reconciliation is Doco-CD's self-healing. It watches Docker container events and
reacts:

| Event | Meaning | Action |
|---|---|---|
| `die` | Process exited | Redeploy |
| `destroy` | Container removed | Redeploy |
| `stop` | Stopped gracefully | Restart |
| `kill` | Killed by signal | Restart |
| `oom` | Out of memory | Restart |
| `unhealthy` | Health check failed | Restart |

Defaults are `reconciliation: true` with only `unhealthy` enabled, so opt in to
container-death events explicitly in your deployment config. A few upstream details
worth knowing:

- Reconciliation state is in memory. A controller restart loses it until the next
  poll or webhook re-establishes it.
- Flapping health checks are suppressed after `restart_limit` (default 5) restarts
  in `restart_window` (default 5m).

✅ **VERIFIED** on v0.139.0 (tests/RESEARCH.md sec.7): a removed container is
re-deployed in ~1.2-1.5s via the `destroy`/`kill` reconciliation events, and a stopped
container restarts in ~11s. Even with reconciliation off, the next poll heals a
stopped/removed container via change detection (~15s). The shipped config uses
`events: [destroy, kill, unhealthy]`; `die`/`stop` are excluded because they race
normal git redeploys. The graceful no-op when `working_dir`/`compose_files` are absent
is also verified (error logged, retried, no crash, no destructive action).

## Docker contexts and SSH auth

A deployment can target any [Docker context](https://docs.docker.com/engine/manage-resources/contexts/)
with its `context:` setting. The default context is the local socket. Named contexts
let one controller deploy anywhere.

Doco-CD bundles an `ssh` client, so `ssh://user@host` contexts work out of the box if
you mount `~/.docker` (context metadata) and `~/.ssh` (keys, `known_hosts`) into the
controller container. Key requirements: passphrase-free, public key in the remote
user's `authorized_keys`, Ed25519 recommended. Verify from inside the container with:

```sh
docker exec doco-cd ssh -l <user> -o ConnectTimeout=30 -T -- <host> docker system dial-stdio
```

Full walkthrough in [multi-host.md](multi-host.md).

✅ **VERIFIED** SSH transport against a local second engine using an `ssh://127.0.0.1`
context with a bind-mounted socket (see `tests/` helpers).

⚠️ **NOT VERIFIED HERE** SSH deploy to the live `docker-01`/`docker-02` VMs. Those
hosts are provisioned separately and the live run happens once they are ready.

## Transport alternatives (TCP+TLS)

SSH is the demonstrated transport, but the upstream docs also support TCP contexts.
`tcp://host:2376` with TLS certs for a secure remote daemon, plaintext TCP only where
you would accept that risk. No TCP path is exercised in this repo.

⚠️ **NOT VERIFIED HERE** TCP and TCP+TLS transports.

## Multi-host management

One controller, many hosts. Each deployment picks its context, so you can add hosts by
creating contexts and adding deployment entries. Tradeoffs of the centralized model
(privileges, outage behavior, remote file limits) are covered in
[multi-host.md](multi-host.md).

⚠️ **NOT VERIFIED HERE** the full two-host demo run. Mechanics are verified locally
with two engines, live-host execution is pending.

## Controller outage behavior

If the controller container or host goes down, deployed apps keep running. Doco-CD
only orchestrates changes; it is not in the request path and has no restart-policy
role for your app (that is your compose `restart:` policy and the Docker daemon).
When the controller comes back, the next poll re-establishes state. Reconciliation
state is in memory, so event-driven recovery is rebuilt after restart.

⚠️ **NOT VERIFIED HERE** an actual controller outage test.

## Remote host restart behavior

With an SSH context, Doco-CD drives the remote daemon remotely. What restarts what is
worth being clear about: your app's `restart:` policy is applied by the remote Docker
daemon as usual, and controller restarts do not touch running remote containers.
Container-level recovery on remote hosts depends on the remote daemon and your
restart policy, not on Doco-CD being up.

⚠️ **NOT VERIFIED HERE** restart semantics across a live SSH-managed host.

## Adopting existing Compose projects

Doco-CD does not import or adopt running projects automatically. You move a stack by
adding its compose file to the deployment repo and letting Doco-CD deploy it, which
recreates containers under Doco-CD's management. Upstream has a dedicated guide:
[Migrating from Docker Compose](https://github.com/kimdre/doco-cd/wiki/Migrating-from-Docker-Compose).

⚠️ **NOT VERIFIED HERE** a live migration of a pre-existing stack.

## Persistent data considerations

Doco-CD manages containers, not your data. Compose named volumes and bind mounts
survive redeploys and recreations as long as you do not remove them. Two cautions:

- Reverts roll back the *config*, not data. A v1.2.0 database schema does not
  un-migrate itself when you revert to v1.0.0.
- On remote hosts, bind mounts reference paths **on that host**. Files that live only
  on the controller are not shipped to remote targets. See
  [multi-host.md](multi-host.md#limitations).

## Credential handling

House rules this repo follows:

- Nothing sensitive in Git. Secrets come from an external provider or the host, see
  [external-secrets.md](external-secrets.md).
- Tokens and keys go into the controller via env files or mounts that are gitignored
  (see the root `.gitignore`). Never hardcode them in compose files that get committed.
- The demo app never renders, logs, or returns plaintext secrets. `/info` only
  exposes a fingerprint (`sha256:` plus the first 12 hex chars).
- Use disposable demo secrets only.

## Troubleshooting

| Symptom | First things to check |
|---|---|
| Nothing deploys after a push | Is `reference` in the poll config the branch you pushed? Wait one interval. Check `docker logs doco-cd`. |
| Controller will not start, complains about `GIT_AUTH_DOMAINS` | You set a global `GIT_ACCESS_TOKEN` without scoping it. Add a `GIT_AUTH_DOMAINS` entry listing the hosts. |
| Permission denied on docker.sock | Your user cannot reach the daemon. Use sudo or join the `docker` group. |
| SSH context fails | Key passphrase-free? Public key in `authorized_keys`? `known_hosts` populated? Run the `docker system dial-stdio` check from inside the controller. |
| Context metadata errors after mounting `~/.docker` | Files must be readable inside the container. Fix permissions per the upstream Docker Contexts page. |
| App unreachable | Port mapping in the compose file, firewall, and `curl /healthz` from the host itself. |
| Secrets missing | Check provider env vars on the controller, the `op://` (or provider-specific) reference spelling, and cache TTL if enabled. |

For everything else, the upstream wiki's
[Known Limitations](https://github.com/kimdre/doco-cd/wiki/Known-Limitations) page is
the authoritative list.
