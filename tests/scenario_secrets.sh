#!/usr/bin/env bash
# External secrets mechanics + native Compose secrets over the docker-02
# context. Uses a disposable local OpenBao (vault image) as the provider to
# validate provider-chain mechanics; the live 1Password Connect acceptance is
# owned by the lead (see tests/RESEARCH.md "UNVERIFIED" section).
#
# STATUS: STAGED for QA. Marked UNVERIFIED until run with a live provider.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BAO_NAME="${BAO_NAME:-doco-bao}"
BAO_TOKEN="${BAO_TOKEN:-doco-token-12345}"

echo ">>> ensure second engine + docker-02 context (for the native-secret leg)"
bash "$(dirname "${BASH_SOURCE[0]}")/second-engine.sh"

echo ">>> disposable OpenBao"
if ! docker inspect "$BAO_NAME" >/dev/null 2>&1; then
  docker run -d --name "$BAO_NAME" \
    --cap-add=IPC_LOCK \
    -e VAULT_DEV_ROOT_TOKEN_ID="$BAO_TOKEN" \
    -p 127.0.0.1:18200:8200 \
    hashicorp/vault:latest server -dev >/dev/null
  sleep 4
  # seed a KV secret (KV v2 at secret/)
  docker exec "$BAO_NAME" sh -c \
    "export VAULT_ADDR=http://127.0.0.1:8200 VAULT_TOKEN=$BAO_TOKEN; \
     vault secrets enable -path=secret kv-v2; \
     vault kv put secret/demo username=op_me password=op_s3cret"
fi

mkdir -p "$BASE_DIR"
DIR="$BASE_DIR/secrets"
rm -rf "$DIR" 2>/dev/null || true
mkdir -p "$DIR/app"
cat > "$DIR/.doco-cd.yml" <<'EOF'
name: gitops-demo
working_dir: app
compose_files: [compose.yaml]
external_secrets:
  DEMO_SECRET: "kv:secret:demo:password"
EOF
cat > "$DIR/app/compose.yaml" <<'EOF'
services:
  app:
    image: gitops-demo:v1.0.0
    pull_policy: never
    restart: unless-stopped
    environment:
      DEMO_SECRET: "${DEMO_SECRET}"
EOF
( cd "$DIR" && git init -q -b main . && git add -A \
  && git -c user.email=t@l -c user.name=t commit -qm initial )

docker rm -f "$CTRL_NAME" >/dev/null 2>&1 || true
docker run -d --name "$CTRL_NAME" \
  -e TZ=America/Chicago \
  -e SECRET_PROVIDER=openbao \
  -e SECRET_PROVIDER_SITE_URL=http://host.docker.internal:18200 \
  -e SECRET_PROVIDER_ACCESS_TOKEN="$BAO_TOKEN" \
  -e POLL_CONFIG="- source: git
  url: /local-repos/secrets
  reference: main
  interval: 15" \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$BASE_DIR":/local-repos:ro \
  -v "$CTRL_DATA":/data \
  --add-host host.docker.internal:host-gateway \
  --restart unless-stopped "$DOCO_IMAGE" >/dev/null
sleep 25

echo ">>> container == env DEMO_SECRET should be op_s3cret (fingerprint in /info)"
docker ps -a --filter name=gitops-demo-app-1 --format '{{.Names}} | {{.Status}}'
CID=$(docker ps -q --filter name=gitops-demo-app-1 || true)
[ -n "$CID" ] && docker exec "$CID" sh -c 'echo DEMO_SECRET=$DEMO_SECRET' || echo "no container yet - check controller logs"
echo ">>> STATUS: run to record PASS/FAIL (UNVERIFIED until then)."
