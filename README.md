# tiny-platform

> A single-node k3s platform on Google Cloud that runs an ML service with GitOps, SLO alerts, runbooks and an ML workflow pipeline.

- Last update: 2026-12-25
- Status: All phases are done. The VM is off between tests.

---

## Summary

- Terraform creates 1 Compute Engine VM with k3s, a network, firewall rules and a static IP.
- The service is the [infer-kit](https://github.com/berkayildi/infer-kit) forged ID detector.
- Argo CD installs Traefik, cert-manager, the monitoring stack and the service from `gitops/`.
- Grafana shows 2 SLOs with their error budgets.
- Alertmanager sends 7 alerts by email when they fire and when they resolve. Each email links to a [runbook](docs/runbooks/).
- Argo Workflows retrains the model. A quality gate decides if the new model is registered.
- All live tests together took 6.6 VM hours and cost less than 2 USD at list price. `make down` deletes the VM.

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

## Results

| Area            | Live result                                                                          |
| --------------- | ------------------------------------------------------------------------------------ |
| GitOps          | A push to git deploys the platform. A revert fixed a bad image in 8 seconds           |
| Scaling         | The HPA scaled from 1 to 3 pods in less than 1 minute. The p95 fell from 2.4 s to 1 s |
| Alerts          | All 7 alerts fired in a drill. 28 emails, 0 failures                                 |
| Incidents       | OOM 12 seconds down, bad image 0 failed requests, full disk 6 minutes down           |
| ML workflow     | The gate passed a good model and stopped a bad model                                 |

### Alert history

All drills ran on 2026-12-25:

| Test            | Alerts that fired                                                                                               | Emails | Failed |
| --------------- | --------------------------------------------------------------------------------------------------------------- | ------ | ------ |
| Alert test      | `SLOBurnRateFast`, `SLOBurnRateSlow`, `MetricsMissing`, `PodRestarted`, `NodeDiskLow`, `NodeMemoryLow`           | 14     | 0      |
| Incident drills | `PodRestarted`, `SLOBurnRateFast`, `SLOBurnRateSlow`, `ImagePullFailed`, `NodeDiskLow`                           | 14     | 0      |

### Cost

- The VM existed 6 times, for 6 hours and 35 minutes in total. The time comes from the Google Cloud audit log.
- The list price is less than 0.25 USD per hour for the VM, the disk and the IP address. The total is less than 2 USD.
- This is an upper limit, not a bill. It uses the price of a larger VM, `e2-standard-4`, in the most expensive region.

## Requirements

- Terraform 1.9 or later, kubectl, Helm, jq. The checks also need kubeconform, promtool and yq. The load test needs k6.
- The gcloud CLI, a Google Cloud project with billing, and an SSH key.
- A Gmail address and a Google app password for the alerts.

## Quick start

```bash
gcloud auth application-default login
cp infra/terraform/terraform.tfvars.example infra/terraform/terraform.tfvars  # set project_id and admin_cidr
cp .env.example .env  # set ALERT_EMAIL and SMTP_PASSWORD in an editor
make up        # create the VM, install k3s, write ./kubeconfig
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes
make bootstrap  # install Argo CD, deploy the platform, wait for HTTPS
make argo-ui    # open the Argo CD UI on localhost:8080
make grafana-ui # open the SLO dashboard on localhost:3000
make alerts-ui  # open Alertmanager on localhost:9093
make load-test  # send traffic for 3 minutes
make retrain    # fine-tune the model and run the quality gate
make workflows-ui # open the Argo Workflows UI on localhost:2746
make ssh        # open a shell on the node
make down      # delete every resource
```

`make tf-check` runs the Terraform checks with no Google Cloud login. `make gitops-check` validates the charts with no cluster. `make rules-test` runs unit tests on the SLO and alert rules. `make ml-test` runs unit tests on the pipeline scripts.

## GitOps

| Path                  | Content                                                        |
| --------------------- | -------------------------------------------------------------- |
| `gitops/bootstrap/`   | Argo CD Helm values                                            |
| `gitops/root/`        | One Argo CD Application for each part of the platform          |
| `gitops/cert-issuers/`| Let's Encrypt production and staging issuers                   |
| `gitops/infer-kit/`   | Deployment, HPA, Service, Ingress and rate limit               |
| `gitops/slo/`         | Metric scrapes, SLO and alert rules, and the Grafana dashboard |
| `gitops/ml/`          | The retrain pipeline, its scripts, volume and permissions      |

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

## Alerts

| Alert             | Fires when                                                        | Severity |
| ----------------- | ----------------------------------------------------------------- | -------- |
| `SLOBurnRateFast` | An SLO burns its budget at 6x over 1 hour and over 5 minutes      | critical |
| `SLOBurnRateSlow` | An SLO burns its budget at 2x over 6 hours and over 30 minutes    | warning  |
| `MetricsMissing`  | Prometheus gets no metrics from a needed target for 5 minutes     | critical |
| `PodRestarted`    | A container restarted in the last 10 minutes                      | warning  |
| `ImagePullFailed` | A container cannot pull its image for 2 minutes                   | warning  |
| `NodeDiskLow`     | The root disk has less than 20% free space for 2 minutes          | warning  |
| `NodeMemoryLow`   | The node has less than 10% memory available for 2 minutes         | warning  |

- The burn rates fit the 1 day window. 6x for 1 hour spends 25% of the budget, and 2x for 6 hours spends 50%.
- The burn rate alerts need at least 50 requests in the long window.
- The short window resolves the alert soon after the errors stop.
- The alerts of the monitoring chart stay in the Alertmanager UI and do not go to email.

Live test on 2026-12-25, before `ImagePullFailed` existed. All 6 alerts fired and resolved. The [incident drills](#incident-drills) tested `ImagePullFailed`. Alertmanager sent 14 emails with 0 failures:

| Alert             | Drill                                                                |
| ----------------- | -------------------------------------------------------------------- |
| `SLOBurnRateFast` | All `infer-kit` pods deleted during the load test, 21% bad responses |
| `SLOBurnRateSlow` | The same load test, for both SLOs                                    |
| `MetricsMissing`  | A NetworkPolicy blocked the `infer-kit` scrape, `/health` stayed up  |
| `PodRestarted`    | The Grafana process was killed on the node                           |
| `NodeDiskLow`     | A temporary file left 17% of the root disk free                      |
| `NodeMemoryLow`   | A temporary process left about 450 MB of memory available            |

## Incident drills

`make drill-oom` and `make drill-disk` break the live platform on purpose. [docs/drills.md](docs/drills.md) has the steps and the results.

Live test on 2026-12-25:

| Drill     | Result                                                                                              |
| --------- | --------------------------------------------------------------------------------------------------- |
| OOM       | About 12 seconds down. `PodRestarted` fired and the container restarted                             |
| Bad image | No outage, because the old pod stayed. `ImagePullFailed` fired, and a git revert fixed it           |
| Full disk | 6 minutes down. The kubelet evicted the service and Prometheus, so the SLO alert came after the recovery |

The [postmortem](docs/postmortems/2026-12-25-full-disk.md) of the full disk drill has the timeline, the root cause and 4 action items.

## ML workflow

`make retrain` starts 5 steps. A failed step stops the pipeline:

| Step       | Work                                                                                     |
| ---------- | ---------------------------------------------------------------------------------------- |
| `fetch`    | Download the SIDTD dataset and the infer-kit training code once, and check their sha256   |
| `train`    | Fine-tune the champion model on the train split                                          |
| `evaluate` | Score the new model and the champion on the same 213 test images                         |
| `gate`     | Stop if accuracy is below 0.97, ROC AUC is below 0.99, or either is more than 0.01 below the champion |
| `register` | Copy the model to the registry volume and make it the champion                           |

- The first champion is the model in the infer-kit image. The registry keeps the last 3 versions.
- The steps use the serving image, so training and serving use the same preprocessing code.
- `make retrain EPOCHS=1 LR=0.1` gives a bad model on purpose, and the gate stops it.
- One epoch takes about 12.5 minutes on the VM. The pipeline stops after 3 hours, so use at most 12 epochs.
- The dataset server does not send its intermediate certificate, so `gitops/ml/scripts/` holds a copy.
- The dataset is [SIDTD](https://github.com/Oriolrt/SIDTD_Dataset), CC BY-SA 2.5. It has only synthetic documents.

Results of the live test on 2026-12-25, 1 epoch for each run:

| Run              | Learning rate | Accuracy | ROC AUC | Gate   | Champion after the run | Duration     |
| ---------------- | ------------- | -------- | ------- | ------ | ---------------------- | ------------ |
| Released model   | -             | 0.972    | 0.9998  | -      | Released model         | -            |
| Good run         | 1e-5          | 0.986    | 0.9999  | Passed | Good run               | 19 min 25 s  |
| Bad run          | 0.1           | 0.531    | 0.482   | Failed | Good run               | 15 min 17 s  |

- The good run made 3 errors on the 213 test images. The released model made 6. The set is small, so this does not prove a better model.
- The service returned HTTP 200 on all 47 health checks during the 2 runs. The slowest answer took 0.4 seconds.
- Node memory reached 5.9 GiB of 8 GiB.
- The first run failed in `fetch` because of the missing certificate. The later steps did not start.

## Security

- SSH and the Kubernetes API accept only `admin_cidr`.
- Only ports 80 and 443 are public.
- Only `/predict` and `/health` are public, with request limits per client IP. The Argo CD UI, Grafana and `/metrics` are private.
- The bootstrap script creates a random Grafana password in the cluster.
- The alert address and the SMTP password are in `.env` and in the cluster, not in git.
- The Argo Workflows UI has no login. It is private, a NetworkPolicy blocks other pods, and its rights stop at the `ml` namespace. That namespace rejects privileged and `hostPath` pods.
- The pipeline pods can only report step results to the Kubernetes API.
- The image is pinned by digest.
- State, tfvars and kubeconfig are git-ignored.

## Limits

- The availability SLO does not count `429`, also when the shared limit of 20 open requests rejects a client. The dashboard shows `429` separately.
- The latency SLO misses requests that a new pod answers before its first scrape, because infer-kit creates the series on the first request.
- A registered model does not go to the live service. That needs a new infer-kit image and a commit with its digest.
- The pipeline trains on the same data each time, so it shows the process and not a better model.
- Single node, so no high availability. When the VM or Prometheus is down, no alert can fire.

## Licence

MIT
