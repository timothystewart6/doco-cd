#!/usr/bin/env bash
set -euo pipefail

DOCO2_HOST="${DOCO2_HOST:-docker-02.local.techtronic.us}"
DOCO2_USER="${DOCO2_USER:-automation}"
DOCO2_SSH_PORT="${DOCO2_SSH_PORT:-22}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONTROLLER_CTX_DIR="${CONTROLLER_CTX_DIR:-$HOME/doco-cd-bootstrap}"
mkdir -p "$CONTROLLER_CTX_DIR"
mkdir -p "$HOME/.ssh"

if docker context inspect docker-02 >/dev/null 2>&1; then
  echo "docker context 'docker-02' already exists - leaving it untouched"
else
  echo "Creating docker context 'docker-02' -> ssh://${DOCO2_USER}@${DOCO2_HOST}"
  docker context create docker-02 \
    --description "Demo remote Docker host (SSH transport)" \
    --docker "host=ssh://${DOCO2_USER}@${DOCO2_HOST}:${DOCO2_SSH_PORT}"
fi

if ssh-keygen -H -F "$DOCO2_HOST" >/dev/null 2>&1; then
  echo "host key for '$DOCO2_HOST' already in known_hosts"
elif command -v ssh-keyscan >/dev/null 2>&1; then
  echo "Adding '$DOCO2_HOST' to ~/.ssh/known_hosts"
  ssh-keyscan -p "$DOCO2_SSH_PORT" -t ed25519,rsa "$DOCO2_HOST" >>"$HOME/.ssh/known_hosts" 2>/dev/null || true
else
  echo "WARN: ssh-keyscan not found; add '$DOCO2_HOST' to ~/.ssh/known_hosts manually"
fi

if [ -f "$SCRIPT_DIR/poll.yaml" ]; then
  cp "$SCRIPT_DIR/poll.yaml" "$CONTROLLER_CTX_DIR/poll.yaml"
  echo "poll.yaml copied to $CONTROLLER_CTX_DIR/poll.yaml"
else
  echo "ERROR: $SCRIPT_DIR/poll.yaml missing" >&2
  exit 1
fi

echo
echo "Done. Next steps:"
echo "  cp $SCRIPT_DIR/.env.example $CONTROLLER_CTX_DIR/.env   # fill GIT_ACCESS_TOKEN if private"
echo "  cd $SCRIPT_DIR && docker compose up -d                  # start the controller"
echo
echo "Verify the remote context from inside the controller:"
echo "  docker exec \$(docker ps -qf name=doco-cd) docker --context docker-02 info | head -5"
echo "  (needs a passphrase-free key for $DOCO2_USER@$DOCO2_HOST and the"
echo "   public key in the remote authorized_keys - see tests/RESEARCH.md)"
