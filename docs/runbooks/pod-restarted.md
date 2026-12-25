# Pod restarted

> Steps for the `PodRestarted` alert. Alert rules: [rules.yaml](../../gitops/slo/rules.yaml). Drills: [drills.md](../drills.md).

- Last update: 2026-12-25

---

## Summary

- Impact: a short outage when the pod is the only replica. A crash loop gives a long outage.
- The labels give the namespace, the pod and the container.

## Find the cause

1. Read the reason of the last stop:

   ```bash
   kubectl -n <namespace> get pod <pod> -o jsonpath='{range .status.containerStatuses[*]}{.name}{" "}{.restartCount}{" "}{.lastState.terminated.reason}{" "}{.lastState.terminated.exitCode}{"\n"}{end}'
   ```

2. Read the logs of the old container: `kubectl -n <namespace> logs <pod> -c <container> --previous --tail=50`.
3. Read the events: `kubectl -n <namespace> describe pod <pod>`.

| Reason                    | Cause                                  |
| ------------------------- | -------------------------------------- |
| `OOMKilled`, exit code 137| The container used more than its limit |
| `Error`, other exit codes | The process failed. Read the logs      |
| `Liveness probe failed`   | The process did not answer in time     |

## Fix

1. For one `OOMKilled` event, check the memory use in Grafana. Look for a request pattern or a leak.
2. For more than one, raise `resources.limits.memory` in the chart. The node has 8 GB, so check the free memory first.
3. If the restarts started with a new commit, run `git revert <sha>` and merge the revert.

## Verify

- `restartCount` does not increase for 10 minutes. The alert then resolves.
- `https://<host>/health` returns `200`.
