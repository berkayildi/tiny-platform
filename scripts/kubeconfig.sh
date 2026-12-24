#!/usr/bin/env bash
# Copies the k3s kubeconfig from the node and points it at the public IP
set -euo pipefail
umask 077

IP=$(terraform -chdir=infra/terraform output -raw ipv4)
TARGET=$(terraform -chdir=infra/terraform output -raw ssh_target)
ID=$(terraform -chdir=infra/terraform output -raw instance_id)
OUT=${1:-kubeconfig}

# A replaced VM keeps the IP but has a new host key, so the key is stored per VM
SSH=(ssh -o StrictHostKeyChecking=accept-new -o "HostKeyAlias=tiny-platform-$ID" -o ConnectTimeout=10)

tries=0
until "${SSH[@]}" "$TARGET" sudo test -f /etc/rancher/k3s/k3s.yaml; do
  tries=$((tries + 1))
  if [ "$tries" -ge 60 ]; then
    echo "k3s is not ready on $IP after $tries tries" >&2
    exit 1
  fi
  echo "waiting for k3s on $IP"
  sleep 10
done

TMP=$(mktemp "$OUT.XXXXXX")
trap 'rm -f "$TMP"' EXIT
"${SSH[@]}" "$TARGET" sudo cat /etc/rancher/k3s/k3s.yaml | sed "s/127.0.0.1/$IP/" > "$TMP"
mv "$TMP" "$OUT"
echo "wrote $OUT. Run: export KUBECONFIG=$PWD/$OUT"
