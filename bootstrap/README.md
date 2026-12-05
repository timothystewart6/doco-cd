# bootstrap/

Runs the Doco-CD controller for the demo.

- `compose.yaml` - controller service (pinned `ghcr.io/kimdre/doco-cd:0.139.0`),
  socket + `~/.docker` + `~/.ssh` mounts, `poll.yaml` mount, persistent
  `controller-data` volume, env from `.env`.
- `poll.yaml` - the watched repository and poll interval.
- `.env.example` - placeholder env template (copy to `.env`, never commit).
- `prepare-host.sh` - idempotent host prep: directories, docker contexts
  `docker-01`/`docker-02`, SSH `known_hosts`, copies `poll.yaml`.

Quick start:

```sh
cp .env.example .env      # fill in GIT_ACCESS_TOKEN (optional for public repo)
./prepare-host.sh         # idempotent: creates contexts + known_hosts + poll.yaml
docker compose up -d      # start the controller
docker compose logs -f    # watch it pick up the repository
```

The controller must do `docker stop/rm` reconciliation without being stopped
itself; `restart: unless-stopped` keeps it up.

See `tests/RESEARCH.md` for the verified behaviors of this exact image version.
