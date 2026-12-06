#!/usr/bin/env bash
# Shared helpers for the acceptance scripts. Sourced, not executed.
#
# SAFETY: everything these scripts create uses the prefixes set below
# (controller name, data volume, fixture dirs). Cleanup only touches those
# exact names/globs. Never docker system prune, never touch unrelated
# containers.
set -euo pipefail

DOCO_IMAGE="${DOCO_IMAGE:-ghcr.io/kimdre/doco-cd:0.139.0}"
CTRL_NAME="${CTRL_NAME:-doco-acc-controller}"
CTRL_DATA="${CTRL_DATA:-doco-acc-data}"
BASE_DIR="${BASE_DIR:-/tmp/doco-accept}"
FAILED=0

log()  { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
pass() { printf 'PASS  %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*"; FAILED=$((FAILED+1)); }

# start_controller <fixture_dir_name> [extra_poll_yaml]
# Mounts BASE_DIR read-only at /local-repos so `url: /local-repos/<name>` works.
start_controller() {
  local name="$1" extra="${2:-}" poll
  poll="- source: git
  url: /local-repos/${name}
  reference: main
  interval: 15"
  [ -n "$extra" ] && poll="${poll}
${extra}"
  cleanup_all
  docker run -d --name "$CTRL_NAME" \
    -e TZ=America/Chicago \
    -e POLL_CONFIG="$poll" \
    -v /var/run/docker.sock:/var/run/docker.sock \
    -v "$BASE_DIR":/local-repos:ro \
    -v "$CTRL_DATA":/data \
    --restart unless-stopped \
    "$DOCO_IMAGE" >/dev/null
  sleep 12
}

stop_controller() { docker rm -f "$CTRL_NAME" >/dev/null 2>&1 || true; }
# cleanup_all removes ONLY the controller container and its named data volume.
# It never touches $BASE_DIR (the fixtures) so it may be called before making
# a new fixture / starting the controller.
cleanup_all() {
  stop_controller
  docker volume rm -f "$CTRL_DATA" >/dev/null 2>&1 || true
}
# Remove the fixture tree - ONLY for the very end of a script run.
rm_fixture() { [ -d "$BASE_DIR" ] && find "$BASE_DIR" -mindepth 1 -delete >/dev/null 2>&1 || true; }

# make_fixture <dirname> <welcome_text>
make_fixture() {
  local dir="$BASE_DIR/$1" welcome="${2:-Hello World}"
  mkdir -p "$dir/app"
  cat > "$dir/.doco-cd.yml" <<'EOF'
name: gitops-demo
working_dir: app
compose_files:
  - compose.yaml
reconciliation:
  enabled: true
  events: [destroy, kill, unhealthy]
# Safety on a shared engine: never prune unrelated images or orphans.
remove_orphans: false
prune_images: false
EOF
  cat > "$dir/app/compose.yaml" <<EOF
services:
  app:
    image: gitops-demo:v1.0.0
    pull_policy: never
    restart: unless-stopped
    ports:
      - "127.0.0.1:18080:8080"
    environment:
      DOCKER_HOST_NAME: docker-01
      WELCOME_MESSAGE: $welcome
EOF
  ( cd "$dir" || exit 1
    git init -q -b main .
    git add -A
    git -c user.email=test@local -c user.name=test commit -qm initial )
}

commit_fixture() { # commit current fixture changes (call from repo dir)
  git add -A
  git -c user.email=test@local -c user.name=test commit -qm "$1"
}

wait_container() { # <name> <seconds>
  local i=0
  while [ "$i" -lt "$2" ]; do
    docker inspect "$1" >/dev/null 2>&1 && return 0
    sleep 1; i=$((i+1))
  done
  return 1
}

wait_healthy() { # <name> <seconds>
  local i=0
  while [ "$i" -lt "$2" ]; do
    [ "$(docker inspect -f '{{.State.Health.Status}}' "$1" 2>/dev/null)" = "healthy" ] && return 0
    sleep 1; i=$((i+1))
  done
  return 1
}

container_id() { docker inspect -f '{{.Id}}' "${1:-gitops-demo-app-1}" 2>/dev/null || echo none; }
container_version() {
  curl -sf -m2 "http://127.0.0.1:18080/info" 2>/dev/null \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["version"])' 2>/dev/null \
    || echo none
}

# wait_new_id <old_id> <seconds> : echo 1 once the container id differs
wait_new_id() {
  local old="$1" secs="$2" i=0
  while [ "$i" -lt "$secs" ]; do
    if [ "$(container_id)" != "$old" ] && [ "$(container_id)" != "none" ]; then
      return 0
    fi
    sleep 1; i=$((i+1))
  done
  return 1
}
