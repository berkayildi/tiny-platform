# tiny-platform

> A single-node k3s platform on Google Cloud that runs an ML service with GitOps, SLO alerts, runbooks and an ML workflow pipeline.

- Last update: 2026-12-25
- Status: Phases 0 and 1 are done. The VM is off between tests.

---

## Summary

- Terraform creates 1 Compute Engine VM with k3s, a network, firewall rules and a static IP.
- The service is the [infer-kit](https://github.com/berkayildi/infer-kit) forged ID detector.
- Argo CD installs Traefik, cert-manager and the service from `gitops/`.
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

- Terraform 1.9 or later, kubectl, Helm, jq. `make gitops-check` also needs kubeconform.
- The gcloud CLI, a Google Cloud project with billing, and an SSH key.

## Quick start

```bash
gcloud auth application-default login
cp infra/terraform/terraform.tfvars.example infra/terraform/terraform.tfvars  # set project_id and admin_cidr
make up        # create the VM, install k3s, write ./kubeconfig
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes
make bootstrap  # install Argo CD, deploy the platform, wait for HTTPS
make argo-ui    # open the Argo CD UI on localhost:8080
make down      # delete every resource
```

`make tf-check` runs the Terraform checks with no Google Cloud login. `make gitops-check` validates the charts with no cluster.

## GitOps

| Path                  | Content                                                        |
| --------------------- | -------------------------------------------------------------- |
| `gitops/bootstrap/`   | Argo CD Helm values                                            |
| `gitops/root/`        | One Argo CD Application for each part of the platform          |
| `gitops/cert-issuers/`| Let's Encrypt production and staging issuers                   |
| `gitops/infer-kit/`   | Deployment, HPA, Service, Ingress and rate limit               |

![Argo CD shows 5 healthy and synced Applications](docs/img/argo-cd-applications.png)

![The infer-kit resource tree in Argo CD](docs/img/argo-cd-infer-kit.png)

Live test on 2026-12-25:

- All 5 Applications were synced and healthy about 3 minutes after the bootstrap started.
- `/predict` labelled the forged sample `forged` over HTTPS with a trusted certificate.
- A burst of 150 requests gave 40 `200` and 110 `429` responses.
- Argo CD restored a deleted Service in about 1 second.

Notes:

- The host name is `infer-kit.<ip>.sslip.io`. The bootstrap script sets it, so no IP address is in git.
- `make bootstrap REVISION=<branch>` deploys a pushed branch.
- `make bootstrap ISSUER=letsencrypt-staging` uses untrusted test certificates, with no production rate limit.

## Security

- SSH and the Kubernetes API accept only `admin_cidr`.
- Only ports 80 and 443 are public.
- Only `/predict` and `/health` are public, with request limits per client IP. The Argo CD UI and `/metrics` are private.
- The image is pinned by digest.
- State, tfvars and kubeconfig are git-ignored.

## Limits

- Single node, so no high availability.

## Licence

MIT
