#!/usr/bin/env bash
# Copies the k3s kubeconfig from the node and points it at the public IP
set -euo pipefail

IP=$(terraform -chdir=infra/terraform output -raw ipv4)
OUT=${1:-kubeconfig}

until ssh -o StrictHostKeyChecking=accept-new "root@$IP" test -f /etc/rancher/k3s/k3s.yaml; do
  echo "waiting for k3s on $IP"
  sleep 10
done

ssh "root@$IP" cat /etc/rancher/k3s/k3s.yaml | sed "s/127.0.0.1/$IP/" > "$OUT"
chmod 600 "$OUT"
echo "wrote $OUT. Run: export KUBECONFIG=$PWD/$OUT"
