# Node memory low

> Steps for the `NodeMemoryLow` alert. Alert rules: [rules.yaml](../../gitops/slo/rules.yaml). Drills: [drills.md](../drills.md).

- Last update: 2026-12-25

---

## Summary

- Impact: the kernel can kill any process on the node, k3s included.
- The node has 8 GB of memory and no swap.

## Find the cause

1. List the pods by memory: `kubectl top pods -A --sort-by=memory | head`.
2. Open a shell with `make ssh`. List the processes: `ps aux --sort=-rss | head`.
3. Compare the two lists. A large process that is not in a pod runs on the host.

## Fix

1. For a host process that you can identify, stop it.
2. For a pod with no memory limit, add a limit in git.
3. For too many `infer-kit` pods, lower `maxReplicas` in `gitops/infer-kit/templates/hpa.yaml`.
4. If the use is real, raise `machine_type` in Terraform. This restarts the VM.

## Verify

- `free -m` on the node shows more than 10% available.
- `kubectl get pods -A` shows no new restarts.
