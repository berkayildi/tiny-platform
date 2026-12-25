# Incident drills

> Steps for 3 failure drills on the live platform. Fixes are in the [runbooks](runbooks/).

- Last update: 2026-12-25

---

## Summary

- Each drill breaks 1 part, waits for the alert, and uses only the runbook to fix it.
- All 3 drills ran on 2026-12-25. The runbooks led to the cause each time.
- The full disk drill has a [postmortem](postmortems/2026-12-25-full-disk.md).

## Results

| Drill     | Impact on `/predict`                 | Alert after the start           | Recovery                                  |
| --------- | ------------------------------------ | ------------------------------- | ----------------------------------------- |
| OOM       | About 12 s down, 9 failed requests   | `PodRestarted` in about 30 s    | Kubernetes restarted the container        |
| Bad image | None, 0 failed requests              | `ImagePullFailed` in 2 min 23 s | 8 s after the push of the revert          |
| Full disk | 6 min 18 s down, about 350 failed    | `NodeDiskLow` in 2 min 24 s     | 5 min 48 s after the file delete          |

- With about 40 requests per minute, 9 failed requests are enough to fire `SLOBurnRateFast` for availability.
- The bad image drill started while the SLO alerts of the OOM drill were active. The request counts show that it caused no errors.

## Before a drill

1. Run `make up` and `make bootstrap REVISION=<branch>`.
2. Run `make alerts-ui` in a second terminal.
3. Run `VUS=1 THINK=1 DURATION=20m make load-test` in a third terminal, so that an outage is visible. More load breaks the latency SLO without a drill.
4. Check that `kubectl -n infer-kit get hpa` shows 1 replica. With more replicas, an OOM kill gives no outage.

## Drills

| Drill     | Start                       | Expected alerts                                    | Runbook                                              |
| --------- | --------------------------- | -------------------------------------------------- | ---------------------------------------------------- |
| OOM       | `make drill-oom`            | `PodRestarted` and both SLO burn rate alerts       | [pod-restarted.md](runbooks/pod-restarted.md)        |
| Bad image | A commit with a bad digest  | `ImagePullFailed`, and no SLO alert                | [image-pull-failed.md](runbooks/image-pull-failed.md)|
| Full disk | `make drill-disk FREE=17`, then `FREE=3` | `NodeDiskLow`. `SLOBurnRateFast` only if monitoring survives | [node-disk-low.md](runbooks/node-disk-low.md)        |

### Bad image

1. Change `image.digest` in `gitops/infer-kit/values.yaml` to `sha256:` and 64 zeros.
2. Commit and push the change to the branch that Argo CD follows.
3. Revert the commit and push when the alert fires.

### Full disk

1. Run `make drill-disk FREE=17`. Wait for `NodeDiskLow`.
2. Run `make drill-disk FREE=3`. The kubelet sets `DiskPressure` and evicts pods. It can evict Prometheus, Alertmanager and Traefik, so a missing email is a possible result.
3. Run `make drill-disk-clean` to end the drill.
