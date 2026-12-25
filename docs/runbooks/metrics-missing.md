# Metrics missing

> Steps for the `MetricsMissing` alert. Alert rules: [rules.yaml](../../gitops/slo/rules.yaml). Drills: [drills.md](../drills.md).

- Last update: 2026-12-25

---

## Summary

- Impact: the SLO and node alerts are blind. The service can be healthy or down.
- The `target` label gives the source: `traefik`, `infer-kit`, `node-exporter` or `kube-state-metrics`.

## Find the cause

1. Check the service: `curl -fsS https://<host>/health`. If it fails, use [slo-burn-rate.md](slo-burn-rate.md) first.
2. Check the target pod: `kubectl get pods -A | grep <target>`.
3. Read the scrape error in Prometheus:

   ```bash
   kubectl -n monitoring port-forward svc/monitoring-prometheus 9090:9090
   curl -s localhost:9090/api/v1/targets \
     | jq -r '.data.activeTargets[] | select(.health != "up") | [.labels.job, .lastError] | @tsv'
   ```

| Sign                              | Cause                                      |
| --------------------------------- | ------------------------------------------ |
| The target is absent from the list| The monitor or the pod labels changed      |
| `context deadline exceeded`       | A NetworkPolicy, or an overloaded pod      |
| `connection refused`              | The pod is down, or the port changed       |

## Fix

1. For a changed label or port, correct `gitops/slo/monitors.yaml` in git.
2. For a NetworkPolicy, list the policies with `kubectl get networkpolicy -A`. Allow the `monitoring` namespace.
3. For a pod that is down, use [pod-restarted.md](pod-restarted.md).

## Verify

- The target is in the list with health `up`. This command must print it:

  ```bash
  curl -s localhost:9090/api/v1/targets \
    | jq -r '.data.activeTargets[] | select(.health == "up") | .labels.job' | sort -u
  ```
