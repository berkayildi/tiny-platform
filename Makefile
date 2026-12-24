.PHONY: tf-init tf-check gitops-check up bootstrap argo-ui down kubeconfig

TF := infra/terraform
CRD_SCHEMAS := https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json

tf-init:
	terraform -chdir=$(TF) init

# Offline checks, no Google Cloud login needed
tf-check:
	terraform -chdir=$(TF) fmt -check -recursive
	terraform -chdir=$(TF) init -backend=false -input=false >/dev/null
	terraform -chdir=$(TF) validate

# Renders the charts and validates them against the Kubernetes and CRD schemas
gitops-check:
	helm lint --quiet gitops/root gitops/infer-kit
	@out=$$(mktemp -d) && trap 'rm -rf "$$out"' EXIT \
		&& helm template gitops/root > "$$out/root.yaml" \
		&& helm template infer-kit gitops/infer-kit --namespace infer-kit > "$$out/infer-kit.yaml" \
		&& kubeconform -strict -summary -kubernetes-version 1.36.0 -schema-location default \
			-schema-location '$(CRD_SCHEMAS)' "$$out" gitops/cert-issuers

up: tf-init
	terraform -chdir=$(TF) apply
	./scripts/kubeconfig.sh

# Set REVISION to a pushed branch to test it before the merge
bootstrap:
	./scripts/bootstrap.sh

argo-ui:
	@echo "http://localhost:8080 user: admin, password:"
	@KUBECONFIG=kubeconfig kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
	KUBECONFIG=kubeconfig kubectl -n argocd port-forward svc/argo-cd-argocd-server 8080:80

down:
	terraform -chdir=$(TF) destroy
	rm -f kubeconfig

kubeconfig:
	./scripts/kubeconfig.sh
