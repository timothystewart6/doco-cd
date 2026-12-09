#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo ">>> ensure second engine + docker-02 context"
bash "$(dirname "${BASH_SOURCE[0]}")/second-engine.sh"

mkdir -p "$BASE_DIR"
DIR="$BASE_DIR/multihost"
rm -rf "$DIR" 2>/dev/null || true
mkdir -p "$DIR/deployments/docker-01" "$DIR/deployments/docker-02"

cat > "$DIR/.doco-cd.yml" <<'EOF'
---
name: gitops-demo
working_dir: deployments/docker-01
remove_orphans: false
prune_images: false
---
name: gitops-demo
context: docker-02
working_dir: deployments/docker-02
remove_orphans: false
prune_images: false
EOF
cat > "$DIR/deployments/docker-01/compose.yaml" <<'EOF'
services:
  app:
    image: gitops-demo:v1.0.0
    pull_policy: never
    restart: unless-stopped
    environment:
      DOCKER_HOST_NAME: docker-01
      WELCOME_MESSAGE: Hello World
EOF
cat > "$DIR/deployments/docker-02/compose.yaml" <<'EOF'
services:
  app:
    image: gitops-demo:v1.0.0
    pull_policy: never
    restart: unless-stopped
    environment:
      DOCKER_HOST_NAME: docker-02
      WELCOME_MESSAGE: Hello World
EOF
( cd "$DIR" && git init -q -b main . && git add -A \
  && git -c user.email=t@l -c user.name=t commit -qm initial )

docker rm -f "$CTRL_NAME" >/dev/null 2>&1 || true
docker run -d --name "$CTRL_NAME" \
  -e TZ=America/Chicago \
  -e POLL_CONFIG="- source: git
  url: /local-repos/multihost
  reference: main
  interval: 15" \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$HOME/.docker":/root/.docker:ro \
  -v "$HOME/.ssh":/root/.ssh:ro \
  -v "$BASE_DIR":/local-repos:ro \
  -v "$CTRL_DATA":/data \
  --restart unless-stopped "$DOCO_IMAGE" >/dev/null
sleep 20

echo ">>> containers per engine ($HOME/.docker + dind socket):"
docker ps -a --filter label=com.docker.compose.project=gitops-demo --format 'default:   {{.Names}} | {{.Image}}'
docker --context docker-02 ps -a --filter label=com.docker.compose.project=gitops-demo --format 'docker-02: {{.Names}} | {{.Image}}'

echo ">>> STATUS: run this script (after second-engine.sh) to record the PASS/FAIL line."
