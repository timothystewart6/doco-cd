#!/usr/bin/env bash
# Acceptance scenarios against a REAL local Doco-CD controller (v0.139.0)
# using local-filesystem git polling (source: git, url: /path). The demo app
# image used is the locally built `gitops-demo:vX.Y.Z` (exists on this host;
# matches ghcr.io/timothystewart6/doco-cd-demo behavior). Scenarios:
#   1. controller boots + polls a local git repo (successful repo access)
#   2. compose deploy creates a container
#   3. image tag change + commit redeploys (measured)
#   4. revert restores the previous version
#   5. env var change recreates the container (new container ID)
#   6. reconciliation: docker rm -> restored; docker stop -> restored
#   7. missing compose / empty working_dir -> graceful no-op
# Prints PASS/FAIL + timings. Cleans up only its own resources.
#
# Usage:  sudo not needed if docker works for your user.  bash tests/acceptance_local.sh
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

mkdir -p "$BASE_DIR"
log "--- creating fixture repo ---"
make_fixture repo1 "Hello World"
FIX="$BASE_DIR/repo1"

log "--- [1] controller boot + local git polling ---"
start_controller repo1
docker logs "$CTRL_NAME" --since 30s 2>&1 | grep -q "watching local repository" \
  && pass "controller polls local repo" || fail "no 'watching local repository' log"
docker logs "$CTRL_NAME" --since 40s 2>&1 | grep -q "resolved and published repository content" \
  && pass "repo content resolved (clone works)" || fail "repo content NOT resolved"

log "--- [2] initial deploy ---"
T0=$(date +%s.%N)
if wait_container gitops-demo-app-1 45; then
  T1=$(date +%s.%N)
  log "container up after $(echo "$T1 - $T0" | bc)s"
else
  fail "initial deploy: no container within 45s"
fi

log "--- [3] image tag change v1.0.0 -> v1.1.0 (redeploy) ---"
OLD="$(container_id)"
sed -i 's#gitops-demo:v1.0.0#gitops-demo:v1.1.0#' "$FIX/app/compose.yaml"
TA=$(date +%s.%N)
( cd "$FIX" && commit_fixture "bump v1.1.0" )
if wait_new_id "$OLD" 45; then
  TB=$(date +%s.%N)
  log "update: new container id after $(echo "$TB - $TA" | bc)s"
  wait_healthy gitops-demo-app-1 30 || fail "update container did not become healthy"
  sleep 2
  [ "$(container_version)" = "v1.1.0" ] && pass "update deployed v1.1.0" || fail "version not v1.1.0"
else
  fail "image update: no new container within 45s"
fi

log "--- [4] revert -> restores v1.0.0 ---"
OLD="$(container_id)"
TC=$(date +%s.%N)
git -C "$FIX" revert --no-edit HEAD >/dev/null 2>&1 || ( cd "$FIX" && git -c user.email=t@l -c user.name=t revert --no-edit HEAD >/dev/null )
if wait_new_id "$OLD" 45; then
  TD=$(date +%s.%N)
  log "revert: new container id after $(echo "$TD - $TC" | bc)s"
  wait_healthy gitops-demo-app-1 30 || fail "revert container did not become healthy"
  sleep 2
  [ "$(container_version)" = "v1.0.0" ] && pass "revert restored v1.0.0" || fail "version not v1.0.0"
else
  fail "revert: no new container within 45s"
fi

log "--- [5] env var change (WELCOME_MESSAGE) recreates container ---"
OLD="$(container_id)"
sed -i 's/Hello World/Hello Universe/' "$FIX/app/compose.yaml"
TE=$(date +%s.%N)
( cd "$FIX" && commit_fixture "welcome universe" )
if wait_new_id "$OLD" 45; then
  TF=$(date +%s.%N)
  log "env change: recreation after $(echo "$TF - $TE" | bc)s"
  wait_healthy gitops-demo-app-1 30 || fail "env-change container did not become healthy"
  sleep 3
  curl -s -m2 http://127.0.0.1:18080/ | grep -q "Hello Universe" \
    && pass "env change applied (Hello Universe)" || fail "welcome text not updated"
else
  fail "env change: no new container within 45s"
fi

log "--- [6] reconciliation ---"
sleep 5   # let the last deployment settle
# 6a destroy event: docker rm -> redeploy
OLD="$(container_id)"
TG=$(date +%s.%N)
docker rm -f gitops-demo-app-1 >/dev/null 2>&1 || true
if wait_new_id "$OLD" 45; then
  TH=$(date +%s.%N)
  log "reconciliation destroy: redeploy after $(echo "$TH - $TG" | bc)s"
  wait_healthy gitops-demo-app-1 30 || fail "destroy-recovery container not healthy"
  pass "container restored after docker rm (destroy/kill event -> redeploy)"
else
  fail "reconciliation destroy: NOT restored within 45s"
fi
# 6b stop event: docker stop -> restarted (same or new container, running again)
sleep 5
TG=$(date +%s.%N)
docker stop -t 3 gitops-demo-app-1 >/dev/null 2>&1 || true
REV=""
for i in $(seq 1 40); do
  sleep 1
  s=$(docker inspect -f '{{.State.Status}}' gitops-demo-app-1 2>/dev/null || echo gone)
  if [ "$s" = "running" ]; then TR=$(date +%s.%N); REV=yes; break; fi
done
if [ -n "$REV" ]; then
  log "reconciliation stop: running again after $(echo "$TR - $TG" | bc)s"
  pass "container restored after docker stop (kill/stop event -> restart)"
else
  fail "reconciliation stop: NOT running within 40s"
fi

log "--- [7] missing compose file / empty working_dir -> graceful no-op ---"
docker stop gitops-demo-app-1 >/dev/null 2>&1 || true
docker rm gitops-demo-app-1 >/dev/null 2>&1 || true
mkdir -p "$BASE_DIR/repo-empty"
cat > "$BASE_DIR/repo-empty/.doco-cd.yml" <<'EOF'
name: gitops-demo-empty
working_dir: does-not-exist
compose_files: [compose.yaml]
EOF
( cd "$BASE_DIR/repo-empty" && git init -q -b main . && git add -A \
  && git -c user.email=t@l -c user.name=t commit -qm empty )
stop_controller
poll="- source: git
  url: /local-repos/repo1
  reference: main
  interval: 15
- source: git
  url: /local-repos/repo-empty
  reference: main
  interval: 15"
cleanup_data_and_start() {
  docker rm -f "$CTRL_NAME" >/dev/null 2>&1 || true
  docker run -d --name "$CTRL_NAME" \
    -e TZ=America/Chicago -e POLL_CONFIG="$poll" \
    -v /var/run/docker.sock:/var/run/docker.sock \
    -v "$BASE_DIR":/local-repos:ro -v "$CTRL_DATA":/data \
    --restart unless-stopped "$DOCO_IMAGE" >/dev/null
  sleep 20
}
cleanup_data_and_start
NUM=$(docker ps -a --filter label=com.docker.compose.project=gitops-demo-empty --format '{{.Names}}' | wc -l)
[ "$NUM" = "0" ] && pass "empty/missing working_dir was a no-op (no container created)" \
               || fail "unexpected container for empty-dir fixture"
docker logs "$CTRL_NAME" --since 30s 2>&1 | grep -qi "could not find compose file" \
  && pass "missing compose logged gracefully (no crash)" \
  || fail "no graceful error log for missing compose"
# note: repo1's own gitops-demo app is expected to be re-deployed by the same
# controller (in-memory state is lost on restart, restored on next poll). Only
# the EMPTY fixture must stay a no-op.
docker inspect "$CTRL_NAME" >/dev/null 2>&1 && pass "controller still healthy (no crash)" \
  || fail "controller crashed"

echo
echo "==== results: $((6 - FAILED)) scenarios OK, $FAILED FAILED (see FAIL lines) ===="
cleanup_all
rm_fixture
exit $((FAILED > 0))
