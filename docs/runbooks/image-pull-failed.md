# Image pull failed

> Steps for the `ImagePullFailed` alert. Alert rules: [rules.yaml](../../gitops/slo/rules.yaml). Drills: [drills.md](../drills.md).

- Last update: 2026-12-25

---

## Summary

- Impact: the new version does not start. The old pods continue to serve, so the SLO alerts stay silent.
- Risk: if an old pod stops, its replacement cannot start.

## Find the cause

1. Read the pull error: `kubectl -n <namespace> describe pod <pod> | grep -i -A3 pull`.
2. Read the image: `kubectl -n <namespace> get pod <pod> -o jsonpath='{.spec.initContainers[*].image} {.spec.containers[*].image}'`.
3. Find the branch that Argo CD follows, then read its commits:

   ```bash
   branch=$(kubectl -n argocd get application infer-kit -o jsonpath='{.spec.source.targetRevision}')
   git fetch origin && git log --oneline -5 "origin/$branch" -- gitops/infer-kit
   ```

| Error                             | Cause                                     |
| --------------------------------- | ----------------------------------------- |
| `not found`, `manifest unknown`   | Wrong digest or tag                       |
| `denied`, `unauthorized`          | The package is private                    |
| `no such host`, `i/o timeout`     | Network, DNS or registry fault            |

## Fix

1. For a wrong digest, run `git revert <sha>`. Merge or push the revert to that branch.
2. Make Argo CD read git now: `kubectl -n argocd annotate application infer-kit argocd.argoproj.io/refresh=normal --overwrite`.
3. For a registry fault, wait. The kubelet tries again at least every 5 minutes.

## Verify

- `kubectl -n infer-kit rollout status deploy/infer-kit` reports success.
- `kubectl -n argocd get applications` shows `Synced` and `Healthy`.
