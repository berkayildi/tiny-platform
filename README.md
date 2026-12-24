# tiny-platform

> A single-node k3s platform on Google Cloud that runs an ML service with GitOps, SLO alerts, runbooks and an ML workflow pipeline.

- Status: Phase 0 code is ready. No cloud resources exist yet.

---

## Summary

- Terraform creates 1 Compute Engine VM with k3s, a network, firewall rules and a static IP.
- The service is the [infer-kit](https://github.com/berkayildi/infer-kit) forged ID detector.
- The VM costs money while it exists. `make down` deletes it.

## Phases

| Phase | Name            | Done when                                                              |
| ----- | --------------- | ---------------------------------------------------------------------- |
| 0     | Infrastructure  | `make up` gives a k3s node and a kubeconfig, `make down` removes it    |
| 1     | GitOps          | Argo CD deploys infer-kit from git to a public HTTPS endpoint          |
| 2     | Monitoring      | Grafana shows 2 SLOs, availability and p95 latency, with error budget  |
| 3     | Alerts          | Alertmanager fires and resolves SLO burn rate and node alerts          |
| 4     | Incident drills | 3 failure drills, 1 runbook for each alert, and 1 postmortem           |
| 5     | ML workflow     | Argo Workflows retrains and evaluates the model behind a quality gate  |
| 6     | Write-up        | Results, alert history and cost in this README                         |

## Requirements

- Terraform 1.9 or later, kubectl, Helm.
- The gcloud CLI, a Google Cloud project with billing, and an SSH key.

## Quick start

```bash
gcloud auth application-default login
cp infra/terraform/terraform.tfvars.example infra/terraform/terraform.tfvars  # set project_id and admin_cidr
make up        # create the VM, install k3s, write ./kubeconfig
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes
make down      # delete every resource
```

`make tf-check` runs the Terraform checks with no Google Cloud login.

## Security

- SSH and the Kubernetes API accept only `admin_cidr`.
- Only ports 80 and 443 are public.
- State, tfvars and kubeconfig are git-ignored.

## Limits

- Single node, so no high availability.

## Licence

MIT
