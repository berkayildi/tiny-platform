# tiny-platform

> A single-node k3s platform on Hetzner Cloud that runs an ML service with GitOps, SLO alerts, runbooks and an ML workflow pipeline.

- Status: Phase 0 code is ready. No cloud resources exist yet.

---

## Summary

- Terraform creates 1 Hetzner VM with k3s, a firewall and an SSH key.
- The service is the [infer-kit](https://github.com/berkayildi/infer-kit) forged ID detector.
- Cost target: about 8 to 10 EUR for 1 month. `make down` deletes everything.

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
- A Hetzner Cloud API token and an SSH key.

## Quick start

```bash
export TF_VAR_hcloud_token=...
cp infra/terraform/terraform.tfvars.example infra/terraform/terraform.tfvars  # set admin_cidr to your IP
make up        # create the VM, install k3s, write ./kubeconfig
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes
make down      # delete every resource
```

`make tf-check` runs the Terraform checks offline, with no token.

## Security

- SSH and the Kubernetes API accept only `admin_cidr`.
- Only ports 80 and 443 are public.
- State, tfvars and kubeconfig are git-ignored.

## Limits

- Single node, so no high availability.

## Licence

MIT
