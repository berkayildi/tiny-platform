# tiny-platform

> A single-node k3s platform on Google Cloud that runs an ML service with GitOps, SLO alerts, runbooks and an ML workflow pipeline.

- Last update: 2026-12-25
- Status: Phases 0, 1 and 2 are done. The VM is off between tests.

---

## Summary

- Terraform creates 1 Compute Engine VM with k3s, a network, firewall rules and a static IP.
- The service is the [infer-kit](https://github.com/berkayildi/infer-kit) forged ID detector.
- Argo CD installs Traefik, cert-manager, the monitoring stack and the service from `gitops/`.
- Grafana shows 2 SLOs with their error budgets.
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

- Terraform 1.9 or later, kubectl, Helm, jq. The checks also need kubeconform, promtool and yq. The load test needs k6.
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
make grafana-ui # open the SLO dashboard on localhost:3000
make load-test  # send traffic for 3 minutes
make down      # delete every resource
```

`make tf-check` runs the Terraform checks with no Google Cloud login. `make gitops-check` validates the charts with no cluster. `make rules-test` runs unit tests on the SLO rules.

## GitOps

| Path                  | Content                                                        |
| --------------------- | -------------------------------------------------------------- |
| `gitops/bootstrap/`   | Argo CD Helm values                                            |
| `gitops/root/`        | One Argo CD Application for each part of the platform          |
| `gitops/cert-issuers/`| Let's Encrypt production and staging issuers                   |
| `gitops/infer-kit/`   | Deployment, HPA, Service, Ingress and rate limit               |
| `gitops/slo/`         | Metric scrapes, SLO recording rules and the Grafana dashboard  |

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

## SLOs

| SLO          | Objective                                     | Measured at | Does not count                |
| ------------ | --------------------------------------------- | ----------- | ----------------------------- |
| Availability | 99% of `/predict` requests, no `5xx` or `499` | Traefik     | `429` from the request limits |
| Latency      | 95% of `/predict` requests under 1 s          | The service | Client network time           |

- The window is 1 day, because the VM runs only for tests. A production service uses 28 or 30 days.
- Availability uses the ingress metrics, because a dead pod cannot report its own errors.

![The Grafana SLO dashboard during the load test](docs/img/grafana-slo.png)

Live test on 2026-12-25, with 6 users for 3 minutes. All `infer-kit` pods were deleted on purpose after about 80 seconds:

- k6 and Traefik counted the same 1342 requests: 1083 `200`, 233 `503`, 2 `502` and 24 `429`.
- All 3 new pods were ready about 20 seconds after the delete.
- Availability fell to 82%, so the test used the 1% error budget about 18 times.
- Latency missed its objective: 81% of requests were under 1 s. The p95 was 2.4 s on 1 pod and about 1 s on 3 pods.
- The HPA scaled from 1 to 3 pods in less than 1 minute.

## Security

- SSH and the Kubernetes API accept only `admin_cidr`.
- Only ports 80 and 443 are public.
- Only `/predict` and `/health` are public, with request limits per client IP. The Argo CD UI, Grafana and `/metrics` are private.
- The bootstrap script creates a random Grafana password in the cluster.
- The image is pinned by digest.
- State, tfvars and kubeconfig are git-ignored.

## Limits

- The availability SLO does not count `429`, also when the shared limit of 20 open requests rejects a client. The dashboard shows `429` separately.
- The latency SLO misses requests that a new pod answers before its first scrape, because infer-kit creates the series on the first request.
- Single node, so no high availability.

## Licence

MIT
