# Node disk low

> Steps for the `NodeDiskLow` alert. Alert rules: [rules.yaml](../../gitops/slo/rules.yaml). Drills: [drills.md](../drills.md).

- Last update: 2026-12-25

---

## Summary

- Impact at less than 20% free: none yet.
- Impact at less than 5% free: the kubelet sets `DiskPressure`, evicts pods and rejects new pods.
- The node is the only node, so an eviction can stop the service and the alerts. See the [postmortem](../postmortems/2026-12-25-full-disk.md).
- A `resolved` email is not a proof. Alertmanager also sends it when Prometheus is down for about 4 minutes.

## Find the cause

1. Check the node condition: `kubectl describe node | grep DiskPressure`.
2. Open a shell with `make ssh`. Find the large paths:

   ```bash
   df -h /
   sudo du -xh --max-depth=3 / 2>/dev/null | sort -h | tail -15
   ```

| Path                             | Content                     |
| -------------------------------- | --------------------------- |
| `/var/lib/rancher/k3s/agent`     | Container images and layers |
| `/var/lib/rancher/k3s/storage`   | Volumes, Prometheus data    |
| `/var/log`                       | Pod logs and the journal    |
| `/var/tmp`, `/tmp`               | Temporary files             |

## Fix

1. Delete temporary files that you can identify.
2. Delete the images that no container uses: `sudo k3s crictl rmi --prune`.
3. Make the journal smaller: `sudo journalctl --vacuum-size=200M`.
4. If the use is real, raise `disk_size_gb` in Terraform. Read the plan before you apply it, because a replaced node loses its data.
5. Do not delete files in `/var/lib/rancher/k3s` by hand.

## Verify

- `df -h /` shows more than 20% free.
- `DiskPressure` is `False`. The kubelet waits about 5 minutes before it clears the condition.
- Every pod runs: `kubectl get pods -A | grep -v Running`.
- Delete the evicted pod records: `kubectl delete pods -A --field-selector status.phase=Failed`. Evicted pods with a clean stop show `Completed`.
