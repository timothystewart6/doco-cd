# External secret as a plain service environment variable

Injects `DEMO_SECRET` into the container as an environment variable, fetched
from an external secret provider at deploy time by doco-cd.

`.doco-cd.yml` (in the deployment repo):

```yaml
name: gitops-demo
working_dir: deployments/docker-01
external_secrets:
  DEMO_SECRET: "op://Vault/demo-item/credential"   # 1Password reference syntax
```

Controller env (1Password Connect):

```env
SECRET_PROVIDER=1password
SECRET_PROVIDER_CONNECT_HOST=http://op-connect-api:8080
SECRET_PROVIDER_CONNECT_TOKEN=<connect-token>
```

The compose service then uses the resolved variable:

```yaml
services:
  app:
    image: ghcr.io/timothystewart6/doco-cd-demo:v1.0.0
    environment:
      DEMO_SECRET: "${DEMO_SECRET}"
```

Observed app behavior: when `DEMO_SECRET` is present, `/info` reports
`secret_fingerprint: "sha256:<12 hex>"`; plaintext is never rendered. External
secrets have higher priority than `.env`/environment values (documented and
mechanically validated with a throwaway OpenBao in tests - the full 1Password
live test is owned by the lead).

Reference syntax per upstream: `op://<vault>/<item>/<field>` (or
`[section/]field`). Connect tokens only reach vaults granted read permission.
