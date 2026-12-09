#!/usr/bin/env bash
# SAFETY: creates ONLY the dind container (doco-dind-*) + docker-02 context.
set -euo pipefail

DIND_NAME="${DIND_NAME:-doco-dind}"
DIND_SOCK="${DIND_SOCK:-/tmp/doco-dind/docker.sock}"
DIND_DATA="${DIND_DATA:-/tmp/doco-dind/data}"

mkdir -p "$(dirname "$DIND_SOCK")" "$DIND_DATA"

echo "--- creating dind engine ---"
if docker inspect "$DIND_NAME" >/dev/null 2>&1; then
  echo "dind '$DIND_NAME' already exists - leaving it"
else
  docker run -d --name "$DIND_NAME" \
    --privileged \
    -v "$DIND_SOCK":/var/run/docker.sock \
    -v "$DIND_DATA":/var/lib/docker \
    docker:29-dind >/dev/null
  echo "dind started"
fi

echo "--- ensuring docker-02 context exists (endpoint unix://$DIND_SOCK) ---"
if docker context inspect docker-02 >/dev/null 2>&1; then
  echo "context docker-02 already exists"
else
  docker context create docker-02 \
    --description "Local second engine (dind) for acceptance tests" \
    --docker "host=unix://$DIND_SOCK"
fi

echo "--- verify context from the LOCAL machine ---"
docker --context docker-02 info --format 'docker-02 engine: {{.ServerVersion}}' || true

echo "--- verify context from INSIDE a controller container ---"
cat > /tmp/doco-verify-ctx.sh <<'SH'
docker --context docker-02 info --format 'inside-controller docker-02 engine: {{.ServerVersion}}'
SH
chmod +x /tmp/doco-verify-ctx.sh

echo
echo "Next: start the controller with ~/.docker mounted and run"
echo "  docker exec <controller> sh -c 'docker --context docker-02 info | head -5'"
