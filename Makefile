.PHONY: tf-init tf-check up down kubeconfig

TF := infra/terraform

tf-init:
	terraform -chdir=$(TF) init

# Offline checks, no Google Cloud login needed
tf-check:
	terraform -chdir=$(TF) fmt -check -recursive
	terraform -chdir=$(TF) init -backend=false -input=false >/dev/null
	terraform -chdir=$(TF) validate

up: tf-init
	terraform -chdir=$(TF) apply
	./scripts/kubeconfig.sh

down:
	terraform -chdir=$(TF) destroy
	rm -f kubeconfig

kubeconfig:
	./scripts/kubeconfig.sh
