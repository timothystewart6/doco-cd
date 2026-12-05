# Multi-host example

Shows the two-deployment pattern from the repository root `.doco-cd.yml`:

- `name: gitops-demo` on the **default** context -> `deployments/docker-01`
- `name: gitops-demo` on the **docker-02** SSH context -> `deployments/docker-02`

The same project/stack name is allowed on different contexts (verified: the
doco-cd stack lock key is `context/name`). The root `.doco-cd.yml` and the
`deployments/<host>/compose.yaml` files are the actual files this example
shows; nothing extra is needed here.

Setup (on the controller host):

```sh
# one-time prep
./bootstrap/prepare-host.sh        # creates docker-02 context + known_hosts
docker context ls                  # docker-02 present, docker default (docker-01)

# start the controller
cd bootstrap && cp .env.example .env && docker compose up -d
```

How the two targets resolve:

| deployment        | context            | what doco-cd uses                         |
|-------------------|--------------------|-------------------------------------------|
| docker-01         | (omitted -> default)| mounted socket `/var/run/docker.sock`    |
| docker-02         | `docker-02` (SSH)  | mounted `~/.docker` + `~/.ssh`, SSH transport |

Verify the remote context from inside the controller:

```sh
docker exec <controller> docker --context docker-02 info | head -5
```

Warnings that apply here (documented upstream, see tests/RESEARCH.md):
- Do NOT set `DOCKER_HOST` in the controller env - it overrides contexts.
- docker-02 needs a passphrase-free SSH key whose public key is in the remote
  `authorized_keys`; `known_hosts` must be pre-populated.
- Configs/secrets with `file:` source do not work over remote (SSH) contexts;
  use inline content or an `environment:`-backed secret (see the secrets
  examples).
