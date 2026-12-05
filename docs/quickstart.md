# Quick Start: One Host, One Repo, Five Minutes

This gets Doco-CD deploying a Compose app on a single Docker host using nothing but
Git. It is the minimal path, on purpose.

## What you need

- One Docker host with Docker Engine and the Docker Compose plugin (`docker --version`
  and `docker compose version` should both work).
- A Git repository you can push to. GitHub, GitLab, Gitea, Forgejo, or any other Git
  server. Public or private.
- Doco-CD itself, run as a container: `ghcr.io/kimdre/doco-cd:v0.139.0`.
- The public demo image `ghcr.io/timothystewart6/doco-cd-demo`, no pull secrets needed.

## What this does NOT require

- **No multi-host setup.** One host, one context, done.
- **No 1Password** or any other secret manager. The demo app needs no secrets.
- **No Dependabot** or Renovate. We bump image tags by hand.
- **No Kubernetes.** Plain Docker Compose.
- **No CI runners.** Git push is the deploy trigger.
- **No inbound webhooks.** Doco-CD polls the repo, so the controller never needs to
  be reachable from the internet.

## Step 1: Put the app config in your repo

Create a repo with two files. A working copy lives in
[`examples/single-host/`](../examples/single-host/) if you would rather copy than type.

`.doco-cd.yml` in the repo root:

```yaml
name: gitops-demo
working_dir: deployments/docker-01
```

`deployments/docker-01/compose.yaml`:

```yaml
services:
  gitops-demo:
    image: ghcr.io/timothystewart6/doco-cd-demo:v1.0.0
    ports:
      - "8080:8080"
    environment:
      DOCKER_HOST_NAME: docker-01
      WELCOME_MESSAGE: Hello World
    restart: unless-stopped
```

Commit and push.

## Step 2: Run the controller

On your Docker host, start Doco-CD with poll config pointing at your repo. The
controller runs in its own container, separate from the app it deploys.

```sh
docker run -d \
  --name doco-cd \
  --restart unless-stopped \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -e TZ=Etc/UTC \
  -e POLL_CONFIG='
- url: https://github.com/<you>/doco-cd-demo.git
  reference: main
  interval: 60
' \
  ghcr.io/kimdre/doco-cd:v0.139.0
```

Two details that matter:

- `reference` is the branch Doco-CD deploys from. Use whatever branch you pushed.
- `interval` is the poll cadence in seconds. 60 is fine for a demo.

For a private repo, add credentials too. See
[docs/advanced.md](advanced.md#git-authentication-and-polling).

## Step 3: Watch it deploy

Follow the logs:

```sh
docker logs -f doco-cd
```

Within one poll interval you should see Doco-CD clone the repo, discover the
`gitops-demo` deployment, pull the `v1.0.0` image, and run the Compose file. It works
much like `docker compose up -d`, just driven by Git.

## Step 4: Open the app

Point your browser at the host:

```
http://<HOST_IP>:8080
```

You should see the demo app with a **blue** v1.0.0. Sanity checks:

```sh
curl http://<HOST_IP>:8080/healthz    # prints: ok
curl http://<HOST_IP>:8080/info       # JSON with version and host identity
```

## Try a change

The whole point is that Git is the deploy button. Edit the image tag in
`deployments/docker-01/compose.yaml` to `v1.1.0`, commit, push, and wait for the next
poll. The app turns **green** with no SSH involved. To roll back, `git revert` the
commit and push, and it goes back to blue.

## Where to go next

- [docs/advanced.md](advanced.md): webhooks vs polling, reconciliation, auth, and more.
- [docs/multi-host.md](multi-host.md): add a second host from the same controller.
- [docs/external-secrets.md](external-secrets.md): keep secrets out of Git.
