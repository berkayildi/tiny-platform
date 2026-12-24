#!/usr/bin/env bash
# Install Argo CD, apply the root Application, then wait for the public endpoint
set -euo pipefail
cd "$(dirname "$0")/.."

export KUBECONFIG="$PWD/kubeconfig"
REVISION="${REVISION:-main}"
ISSUER="${ISSUER:-letsencrypt-prod}"
ARGO_CD_CHART=10.20.14
REPO_URL=https://github.com/berkayildi/tiny-platform.git

# Prints the commit of a branch, a tag or a SHA; reads anonymously, as Argo CD does
resolve() {
  local refs ref sha
  refs="$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ASKPASS=true GIT_TERMINAL_PROMPT=0 \
    git -C / ls-remote "$REPO_URL")" || return 1
  for ref in "refs/heads/$REVISION" "refs/tags/$REVISION^{}" "refs/tags/$REVISION"; do
    sha="$(awk -v ref="$ref" '$2 == ref {print $1}' <<<"$refs")"
    [[ -n "$sha" ]] && { echo "$sha"; return; }
  done
  [[ "$REVISION" =~ ^[0-9a-f]{7,40}$ ]] && echo "$REVISION"
}

if ! resolve >/dev/null; then
  echo "revision $REVISION not found, or $REPO_URL is not public" >&2
  exit 1
fi

ip="$(terraform -chdir=infra/terraform output -raw ipv4)"
host="infer-kit.${ip//./-}.sslip.io"

helm upgrade --install argo-cd argo-cd \
  --repo https://argoproj.github.io/argo-helm --version "$ARGO_CD_CHART" \
  --namespace argocd --create-namespace \
  --values gitops/bootstrap/argo-cd-values.yaml --wait --timeout 5m

# Grafana reads its password from here, so no password is in git
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n monitoring get secret grafana-admin >/dev/null 2>&1 \
  || kubectl -n monitoring create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$(openssl rand -hex 16)"

kubectl apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: root
  namespace: argocd
spec:
  project: default
  source:
    repoURL: "$REPO_URL"
    path: gitops/root
    targetRevision: "$REVISION"
    helm:
      valuesObject:
        revision: "$REVISION"
        host: "$host"
        issuer: "$ISSUER"
  destination:
    server: https://kubernetes.default.svc
    namespace: argocd
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
EOF

kubectl -n argocd annotate application --all argocd.argoproj.io/refresh=normal --overwrite >/dev/null

# True when root and every child Application are healthy and synced to their current spec, at commit $1
deployed() {
  kubectl -n argocd get applications -o json | jq -e --arg sha "$1" '
    (.items | length > 1) and all(.items[];
      .status.sync.status == "Synced" and .status.health.status == "Healthy"
      and .status.sync.comparedTo.source == .spec.source
      and (.spec.source.chart != null or ((.status.sync.revision // "") | startswith($sha))))' >/dev/null
}

# True when the certificate is ready and comes from the requested issuer
certified() {
  kubectl -n infer-kit get certificate infer-kit-tls -o json 2>/dev/null | jq -e --arg issuer "$ISSUER" '
    .spec.issuerRef.name == $issuer
    and any(.status.conditions[]?; .type == "Ready" and .status == "True")' >/dev/null
}

# Staging certificates are not trusted, so skip verification for them only
curl_args=(-fsS -o /dev/null --max-time 5)
[[ "$ISSUER" == letsencrypt-staging ]] && curl_args+=(-k)

for _ in $(seq 60); do
  # Resolved again each time, because the branch can move during the wait
  if sha="$(resolve)" && deployed "$sha" && certified \
    && curl "${curl_args[@]}" "https://$host/health" 2>/dev/null; then
    echo "ready: https://$host/health at $sha"
    exit 0
  fi
  echo "waiting for the Applications, the certificate and https://$host/health"
  sleep 10
done
echo "platform not ready after 10 minutes" >&2
kubectl -n argocd get applications >&2
exit 1
