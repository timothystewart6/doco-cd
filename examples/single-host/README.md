# Single-host quick start

Minimal, self-contained Doco-CD demo on one Docker engine (the default context).
No contexts, no external secrets. All files live in this directory.

```sh
cp ../../bootstrap/.env.example .env   # fill GIT_ACCESS_TOKEN (optional, public repo)
docker compose -f doco-cd/compose.yaml up -d
docker compose -f doco-cd/compose.yaml logs -f
```

Then edit `app/compose.yaml` (change `WELCOME_MESSAGE` or the image tag), commit,
and watch the controller redeploy. The exact commit -> deploy timing and the
reconciliation behaviors for this image version are in `tests/RESEARCH.md`.

The same local-git polling path (`url: /path`, mounted read-only) used by
`tests/acceptance_local.sh` was validated against a live controller for all of
the scenarios in this example.
