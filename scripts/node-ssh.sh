#!/usr/bin/env bash
# Opens a shell on the node, or runs the given command there
set -euo pipefail
cd "$(dirname "$0")/.."

# A caller that retries sets both, so a Terraform error is not retried
TARGET=${TINY_PLATFORM_SSH_TARGET:-$(terraform -chdir=infra/terraform output -raw ssh_target)}
ID=${TINY_PLATFORM_INSTANCE_ID:-$(terraform -chdir=infra/terraform output -raw instance_id)}
# terraform prints nothing and exits 0 without a node, and ssh then connects to localhost
if [[ -z "$TARGET" || -z "$ID" ]]; then
  echo "no node in the Terraform state, run make up" >&2
  exit 1
fi

# A replaced VM keeps the IP but has a new host key, so the key is stored per VM
exec ssh -o StrictHostKeyChecking=accept-new -o "HostKeyAlias=tiny-platform-$ID" \
  -o ConnectTimeout=10 "$TARGET" "$@"
