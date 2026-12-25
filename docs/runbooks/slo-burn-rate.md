# SLO burn rate

> Steps for the `SLOBurnRateFast` and `SLOBurnRateSlow` alerts. Alert rules: [rules.yaml](../../gitops/slo/rules.yaml). Drills: [drills.md](../drills.md).

- Last update: 2026-12-25

---

## Summary

- Impact: clients of `/predict` get errors or slow responses.
- `SLOBurnRateFast` spends 25% of the daily budget in 1 hour. Act now.
- `SLOBurnRateSlow` spends 50% of the daily budget in 6 hours. Act on the same day.
- The `slo` label gives the objective: `availability` or `latency`.

## Find the cause

1. Open the dashboard with `make grafana-ui`. Read the error ratio and the response codes.
2. Check the pods and the events:

   ```bash
   kubectl -n infer-kit get pods,hpa
   kubectl -n infer-kit get events --sort-by=.lastTimestamp | tail -20
   kubectl -n infer-kit logs deploy/infer-kit --tail=50
   ```

3. Check for a new deployment. Find the branch that Argo CD follows, then read its commits:

   ```bash
   branch=$(kubectl -n argocd get application infer-kit -o jsonpath='{.spec.source.targetRevision}')
   git fetch origin && git log --oneline -5 "origin/$branch" -- gitops/infer-kit
   ```

| Sign                                      | Cause                    | Next step                               |
| ----------------------------------------- | ------------------------ | --------------------------------------- |
| `503`, and no pod is ready                | The pods are down        | [pod-restarted.md](pod-restarted.md)    |
| `503`, and pods are `Evicted` or `Pending`| The node has no space    | [node-disk-low.md](node-disk-low.md)    |
| Latency only, and the HPA shows 3 of 3    | Too much traffic         | Raise `maxReplicas`, or lower the limits|
| The errors started with a new commit      | A bad release            | Revert the commit                       |

## Fix

1. For a bad release, run `git revert <sha>` and merge the revert. Argo CD deploys it.
2. For too much traffic, lower `maxInFlight.total` in `gitops/infer-kit/values.yaml`. Clients then get `429`, which does not use the budget.
3. Do not change the cluster with `kubectl edit`. Argo CD restores the state from git.

## Verify

- The 5 minute burn rate on the dashboard is below 1.
- `SLOBurnRateFast` resolves about 5 minutes after the errors stop. `SLOBurnRateSlow` needs about 30 minutes.
