# Multi-Host Management

One Doco-CD controller, several Docker hosts. This is the setup the demo shows: the
controller on the controller host manages `docker-01` through its local socket and
`docker-02` through an SSH Docker context.

Tag legend: ✅ **VERIFIED** here, ⚠️ **NOT VERIFIED HERE** (upstream capability, not
run in this repo yet).

## Docker contexts

A [Docker context](https://docs.docker.com/engine/manage-resources/contexts/) is a
named pointer to a Docker daemon. The default context is the local socket. Pointing a
deployment at a named context with its `context:` setting sends that deployment
everywhere else.

In this demo the root `.doco-cd.yml` holds two deployments, both named `gitops-demo`
(same project name is fine because the contexts differ):

```yaml
name: gitops-demo
context: docker-01
working_dir: deployments/docker-01
---
name: gitops-demo
context: docker-02
working_dir: deployments/docker-02
```

## Creating contexts

Create them on the machine that runs the controller:

```sh
# Remote host over SSH
docker context create docker-02 --docker host=ssh://deploy@docker-02.local.techtronic.us

# Sanity check
docker --context docker-02 info
```

✅ **VERIFIED** the SSH transport itself, against a local second engine with an
`ssh://127.0.0.1` context (see `tests/` helpers).

⚠️ **NOT VERIFIED HERE** the live `docker-02.local.techtronic.us` run. The VMs are
provisioned separately and the live test happens once they are reachable.

## SSH transport and auth

Doco-CD bundles an `ssh` client, so SSH contexts work without extra plugins. You need:

- A **passphrase-free** key (the connection is non-interactive). Ed25519 recommended.
- The public key in the remote user's `~/.ssh/authorized_keys`.
- `known_hosts` pre-populated, or `StrictHostKeyChecking=accept-new`, so first
  connections do not hang on a prompt.
- With multiple keys, an `~/.ssh/config` entry with `IdentityFile` and
  `IdentitiesOnly yes` for the host, because Docker does not try all keys.

Quick check from inside the controller container:

```sh
docker exec doco-cd ssh -l deploy -o ConnectTimeout=30 -T -- docker-02.local.techtronic.us docker system dial-stdio
```

Garbled or hanging output means the SSH path works. `Permission denied` means the key
or `authorized_keys` is wrong.

TCP contexts (`tcp://host:2376`, with TLS for anything serious) are supported by the
upstream client too but are not used here. ⚠️ **NOT VERIFIED HERE**.

## Controller mounts

For any non-default context the controller container needs the Docker CLI config, and
for SSH contexts the keys as well:

```yaml
services:
  doco-cd:
    image: ghcr.io/kimdre/doco-cd:v0.139.0
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - ~/.docker:/root/.docker:ro    # context metadata, needed for all named contexts
      - ~/.ssh:/root/.ssh:ro          # keys + known_hosts, needed for SSH contexts
```

Files must be readable by the user inside the container. `permission denied` errors
pointing at context metadata or keys usually mean host-side permissions, fixable with
`chmod -R a+r ~/.docker/contexts/` and sane `600`/`644` modes on `~/.ssh` files.

## Independent updates

Each deployment is its own project, so you can change hosts without touching the
others. Bump only `deployments/docker-01/compose.yaml` and `docker-02` keeps running
whatever it had. The demo shows this when `docker-01` moves to v1.2.0 (purple) while
`docker-02` stays where it is.

## Multi-host updates

One commit can touch both compose files. Doco-CD then deploys each affected
deployment from that same revision. The demo uses a both-hosts update to move
everything to v1.2.0 in a single push.

⚠️ **NOT VERIFIED HERE** the combined live run of segments 10 through 12. Results
will be recorded in [verification.md](verification.md).

## Controller outage

If the controller goes down, already-deployed apps on both hosts keep running. No
deploys happen until it returns, and the next poll re-establishes state. Your apps'
`restart:` policies are enforced by each host's Docker daemon, not by the controller.

⚠️ **NOT VERIFIED HERE** an actual outage drill.

## Remote host restart behavior

Restarting the controller does not restart or stop remote containers. Container
recovery on remote hosts comes from the remote daemon plus your compose restart
policy. Reconciliation on remote targets behaves like elsewhere, but its in-memory
state resets when the controller restarts.

## Limitations

Known constraints for remote contexts, per the upstream docs:

- **Centralized privileges.** The controller's Docker socket and SSH access are
  powerful credentials. Whoever controls the controller controls every host it
  manages. Scope the SSH user tightly and keep the controller host locked down.
- **Remote bind mounts are host-local.** A bind mount in a compose file resolves on
  the **remote** host. Copy required files there first.
- **Files existing only on the controller are not delivered.** Inline `file_path`
  secrets and inline `configs` do not ship to remote hosts the way local or Swarm
  deployments handle them. Environment-backed secrets read from the remote host's
  environment. See [external-secrets.md](external-secrets.md#remote-delivery-nuances).
- **Project renames are not supported** upstream, because Docker cannot update
  labels. Renaming a project means creating a new one and migrating data.

⚠️ **NOT VERIFIED HERE** these limits on the live hosts. They come from the upstream
[Docker Contexts](https://github.com/kimdre/doco-cd/wiki/Docker-Contexts) and
[Known Limitations](https://github.com/kimdre/doco-cd/wiki/Known-Limitations) pages.
