# Native Compose secret (environment-backed) under /run/secrets/

The app reads `DEMO_SECRET_FILE` (default `/run/secrets/demo_secret`). This
example wires that to a native Compose secret whose value comes from the
`DEMO_SECRET` environment variable (resolved from the external provider).

IMPORTANT: the secret must be declared with `environment:` (NOT `file:`).
`file:` references are resolved on the doco-cd host and then fail on remote
(SSH/TCP) contexts because the remote daemon cannot see the file - a documented
limitation (see upstream Advanced/Docker-Contexts.md). `environment:`-backed
secrets read the value from the environment on the target host and work over
remote contexts.

Compose snippet (matches deployments/docker-01/compose.yaml):

```yaml
services:
  app:
    image: ghcr.io/timothystewart6/doco-cd-demo:v1.0.0
    environment:
      DEMO_SECRET_FILE: /run/secrets/demo_secret
    secrets:
      - demo_secret

secrets:
  demo_secret:
    environment: DEMO_SECRET
```

`DEMO_SECRET` is provided by `external_secrets` in `.doco-cd.yml`:

```yaml
name: gitops-demo
working_dir: deployments/docker-01
external_secrets:
  DEMO_SECRET: "op://Vault/demo-item/credential"
```

Precedence in the app (arch contract): `DEMO_SECRET` env var wins over
`DEMO_SECRET_FILE`; empty means unset.
