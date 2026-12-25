#!/usr/bin/env bash
# Breaks the live platform on purpose; docs/drills.md has the steps and the expected alerts
set -euo pipefail
cd "$(dirname "$0")/.."

export KUBECONFIG="$PWD/kubeconfig"
FILL=/var/tmp/drill-fill

now() { date -u +%H:%M:%SZ; }

# Prints the restart count and the last stop reason of pod $1
restarts() {
  kubectl -n infer-kit get pod "$1" \
    -o jsonpath='{.status.containerStatuses[0].restartCount} {.status.containerStatuses[0].lastState.terminated.reason}'
}

# Allocates more than the 512Mi limit inside the container, so the kernel kills it
oom() {
  local pod before count reason
  pod=$(kubectl -n infer-kit get pods -l app.kubernetes.io/name=infer-kit \
    --field-selector status.phase=Running -o jsonpath='{.items[0].metadata.name}')
  before=$(restarts "$pod")
  echo "$(now) OOM in $pod"
  # The kill ends the exec session with an error
  kubectl -n infer-kit exec "$pod" -c api -- python -c 'b"x" * (1024 << 20)' || true
  for _ in $(seq 15); do
    read -r count reason <<<"$(restarts "$pod")"
    if ((count > ${before%% *})) && [[ "$reason" == OOMKilled ]]; then
      echo "$(now) restarts=$count last=$reason"
      return
    fi
    sleep 2
  done
  echo "no OOM kill in $pod after 30 seconds" >&2
  exit 1
}

# Leaves $1 percent of the root disk free
disk_fill() {
  local free="$1"
  if [[ ! "$free" =~ ^([2-9]|[1-9][0-9])$ ]]; then
    echo "FREE must be 2 to 99" >&2
    exit 1
  fi
  echo "$(now) fill the root disk to $free% free"
  ./scripts/node-ssh.sh sudo bash -s -- "$FILL" "$free" <<'REMOTE'
set -euo pipefail
rm -f "$1"
read -r size avail < <(df -B1 --output=size,avail / | tail -1)
bytes=$((avail - size * $2 / 100))
((bytes > 0)) || { echo "the disk already has less than $2% free" >&2; exit 1; }
fallocate -l "$bytes" "$1"
df -h /
REMOTE
}

disk_clean() {
  echo "$(now) delete the drill file"
  ./scripts/node-ssh.sh "sudo rm -f $FILL && df -h /"
}

case "${1:-}" in
  oom) oom ;;
  disk-fill) disk_fill "${2:-17}" ;;
  disk-clean) disk_clean ;;
  *)
    echo "usage: $0 oom | disk-fill [free-percent] | disk-clean" >&2
    exit 1
    ;;
esac
