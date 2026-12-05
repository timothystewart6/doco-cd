# Doco-CD GitOps Demo

A hands-on demo of [Doco-CD](https://github.com/kimdre/doco-cd), a self-hosted GitOps
tool for Docker Compose. Doco-CD watches a Git repository and applies the Compose
files it finds there to your Docker hosts, so pushing a change to Git is all it takes
to deploy or update your apps.

This is a **demonstration project**, not an official distribution or fork of Doco-CD.
It uses the upstream project pinned to
`ghcr.io/kimdre/doco-cd:v0.139.0`. All Doco-CD behavior comes from upstream. This repo
just shows how to set it up and use it in a realistic homelab-style setup.

![Quickstart demo](images/quickstart.png)

<!-- Screenshot pending. The lead will add images/quickstart.png. -->

## What this repo demonstrates

- One central Doco-CD controller managing two Docker hosts (`docker-01` and `docker-02`)
  from a single Git repository, using native Docker Compose files.
- Full change flow in Git: first deploy, image updates, reverts, and environment
  changes, all done by editing ordinary files and pushing.
- Self-healing through Doco-CD's reconciliation, so a killed or removed container
  comes back without a Git change.
- Multi-host deploys with Docker contexts and the SSH transport.
- Secrets the right way, with 1Password as the featured provider, plus plain
  Docker Compose secrets for comparison.
- Dependabot opening a real version-bump pull request against the demo.

## Why GitOps for Docker Compose?

If you run a homelab or small fleet with Docker Compose, you know the drill. You SSH
into a box, edit a compose file, run `docker compose up -d`, and hope you remember
what you changed. There is no history, no rollback plan, and no clue what is running
where.

GitOps fixes that with almost no new machinery:

- **Everything lives in Git.** Compose files and config are versioned, reviewable,
  and diffable.
- **Git is the deploy button.** Push a commit, the controller deploys. No SSH sessions.
- **Rollback is `git revert`.** Bad update? Undo the commit and the old state comes back.
- **The controller self-heals.** It can detect and restore containers that die or get
  removed, per its reconciliation settings.
- **One place to watch everything.** A single controller can manage multiple hosts,
  which for a homelab is a big simplification.

## The demo app

The workload is a small Python 3.12 web app called `gitops-demo`, published as
`ghcr.io/timothystewart6/doco-cd-demo`. It is intentionally simple so the deployment
behavior is the star:

- Serves a UI on port 8080 with the app version, a welcome message, and the Docker
  host identity it is running on.
- `GET /healthz` returns `ok` for health checks.
- `GET /info` returns JSON with the version, host name, container hostname and IP,
  start time, and a fingerprint of the configured secret. It never returns raw
  environment variables or plaintext secrets.
- Each image version maps to a color in the UI, which makes updates and rollbacks
  easy to see on camera.

| Version | Color | Used for |
|---|---|---|
| v1.0.0 | Blue | First deploy and rollback target |
| v1.1.0 | Green | Manual image update |
| v1.2.0 | Purple | Multi-host and secrets segments |
| v1.3.0 | Amber | Dependabot pull request |

## How it works

One controller runs on the controller host. It polls a Git repository, and the root
`.doco-cd.yml` defines two deployments that point at per-host Compose files:

```
Git repo
├── .doco-cd.yml                    # two deployments: docker-01 and docker-02
├── deployments/
│   ├── docker-01/compose.yaml      # host one, local Docker socket context
│   └── docker-02/compose.yaml      # host two, SSH Docker context
```

The controller deploys `docker-01` through its local Docker socket and `docker-02`
through an SSH Docker context. Both deployments share the project name `gitops-demo`
because they live in different contexts. The full contract, including verified
versions and branch strategy, lives in [docs/architecture.md](docs/architecture.md).

## Getting started

The fastest path is a single host:

➡️ **[docs/quickstart.md](docs/quickstart.md)**

You need one Docker host, Docker Compose, a Git repo, and that is it. No webhooks, no
secret managers, no Kubernetes, no CI.

## Going deeper

- [docs/advanced.md](docs/advanced.md): bootstrap config, repo auth, polling,
  reconciliation, transports, controller tradeoffs, troubleshooting.
- [docs/multi-host.md](docs/multi-host.md): Docker contexts, SSH transport, managing
  several hosts from one controller.
- [docs/external-secrets.md](docs/external-secrets.md): 1Password, Docker Compose
  secrets, precedence, rotation behavior, other providers.
- [docs/dependabot.md](docs/dependabot.md): automated image updates via Dependabot.
- [docs/faq.md](docs/faq.md): the questions people actually ask.
- [docs/verification.md](docs/verification.md): acceptance test results.

## Upstream project

Doco-CD is maintained by [kimdre](https://github.com/kimdre/doco-cd). For full
upstream documentation, settings reference, and the migration guide, see the
[project wiki](https://github.com/kimdre/doco-cd/wiki). This demo pins v0.139.0 and
does not modify or extend it.
