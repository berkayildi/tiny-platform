.PHONY: tf-init tf-check gitops-check rules-test ml-test up bootstrap argo-ui grafana-ui alerts-ui load-test retrain workflows-ui ssh drill-oom drill-disk drill-disk-clean down kubeconfig

SHELL := /bin/bash
TF := infra/terraform
SAMPLE := https://raw.githubusercontent.com/berkayildi/infer-kit/b942937c256e187d2870656378719073e40fd8ba/loadtest/samples/forged.jpg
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
	@diff <(yq .image.digest gitops/infer-kit/values.yaml) \
		<(yq '.spec.templates[] | select(.name == "step") | .container.image | sub(".*@", "")' gitops/ml/workflow-template.yaml) \
		|| { echo "the pipeline and the service use different images"; exit 1; }
	helm lint --quiet gitops/root gitops/infer-kit
	@out=$$(mktemp -d) && trap 'rm -rf "$$out"' EXIT \
		&& helm template gitops/root > "$$out/root.yaml" \
		&& helm template infer-kit gitops/infer-kit --namespace infer-kit > "$$out/infer-kit.yaml" \
		&& kubectl kustomize gitops/slo > "$$out/slo.yaml" \
		&& kubectl kustomize gitops/ml > "$$out/ml.yaml" \
		&& kubeconform -strict -summary -kubernetes-version 1.36.0 -schema-location default \
			-schema-location '$(CRD_SCHEMAS)' "$$out" gitops/cert-issuers

# Unit tests for the SLO and alert rules
rules-test:
	@out=$$(mktemp -d) && trap 'rm -rf "$$out"' EXIT \
		&& yq .spec gitops/slo/rules.yaml > "$$out/rules.yaml" && cp gitops/slo/rules.test.yaml "$$out" \
		&& promtool check rules "$$out/rules.yaml" && promtool test rules "$$out/rules.test.yaml"

# Unit tests for the gate, the registry and the download check
ml-test:
	python3 -B -m unittest discover -s gitops/ml/scripts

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

grafana-ui:
	@echo "http://localhost:3000/d/infer-kit-slo user: admin, password:"
	@KUBECONFIG=kubeconfig kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
	KUBECONFIG=kubeconfig kubectl -n monitoring port-forward svc/grafana 3000:80

alerts-ui:
	@echo "http://localhost:9093"
	KUBECONFIG=kubeconfig kubectl -n monitoring port-forward svc/monitoring-alertmanager 9093:9093

# Sends a forged ID sample from the infer-kit repo to the public endpoint
load-test:
	@out=$$(mktemp -d) && trap 'rm -rf "$$out"' EXIT \
		&& curl -fsSLo "$$out/forged.jpg" $(SAMPLE) \
		&& ingress=$$(KUBECONFIG=kubeconfig kubectl -n infer-kit get ingress infer-kit -o json) \
		&& host=$$(jq -er '.spec.rules[0].host' <<<"$$ingress") \
		&& insecure=$$(jq '.metadata.annotations["cert-manager.io/cluster-issuer"] == "letsencrypt-staging"' <<<"$$ingress") \
		&& k6 run -e IMAGE="$$out/forged.jpg" -e HOST="$$host" -e INSECURE="$$insecure" loadtest/predict.js

# Starts the retrain pipeline; EPOCHS and LR replace the template defaults
retrain:
	@jq -n --arg epochs "$(EPOCHS)" --arg lr "$(LR)" \
		'[{name: "epochs", value: $$epochs}, {name: "learning-rate", value: $$lr} | select(.value != "")]' \
		| jq '{apiVersion: "argoproj.io/v1alpha1", kind: "Workflow", metadata: {generateName: "retrain-"}, spec: {workflowTemplateRef: {name: "retrain"}, arguments: {parameters: .}}}' \
		| KUBECONFIG=kubeconfig kubectl -n ml create -f -

workflows-ui:
	@echo "http://localhost:2746/workflows/ml"
	KUBECONFIG=kubeconfig kubectl -n ml port-forward svc/argo-workflows-server 2746:2746

ssh:
	./scripts/node-ssh.sh

# The drills break the live platform on purpose, see docs/drills.md
drill-oom:
	./scripts/drill.sh oom

# FREE is the percentage of the root disk to leave free
drill-disk:
	./scripts/drill.sh disk-fill $(or $(FREE),17)

drill-disk-clean:
	./scripts/drill.sh disk-clean

down:
	terraform -chdir=$(TF) destroy
	rm -f kubeconfig

kubeconfig:
	./scripts/kubeconfig.sh
