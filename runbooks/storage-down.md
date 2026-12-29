# Runbook: the snapshot storage is down

**Alert or symptom:** "Storage: work is not being saved" is firing. It takes
about 6 minutes, so these signs can appear earlier:

- `kubectl ate suspend actor --mode=sync` hangs, and the actor stays in
  `SUSPENDING`.
- "SLO 2: too many slow wakes" may fire, because a hanging suspend keeps a
  worker busy.
- "Oldest work not in the storage" on the dashboard climbs past 5 minutes.

**What users see:** almost nothing at first. The danger is hidden: recent work
exists only on the node. If the node is lost now, that work is lost.

## Check first

```bash
source ~/reliability-lab/lab.env
kubectl -n ate-system get pod -l app=rustfs
kubectl -n ate-system get deployment rustfs
```

With the Prometheus port-forward running:

```bash
./scripts/query.sh 'max(atelet_snapshot_undurable_age_max_seconds)'
./scripts/query.sh 'sum(atelet_snapshot_upload_overdue_actors)'
```

The first number is the age in seconds of the oldest snapshot that has not
reached the storage. Up to about 300 is normal. The second should be 0.

## How to fix

- **`READY` is `0/0`:** start it again. Its data is on a separate volume:

  ```bash
  kubectl -n ate-system scale deployment rustfs --replicas=1
  kubectl -n ate-system rollout status deployment/rustfs
  ```

- **The pod exists but is not ready:** read why:

  ```bash
  kubectl -n ate-system describe pod -l app=rustfs | tail -30
  kubectl -n ate-system logs -l app=rustfs --tail=50
  ```

**Until the storage is back:**

- Do not restart or drain the node. It holds the only copy of recent work.
- Do not revert actors. That goes back to the last snapshot in the storage.
- Avoid `--mode=sync`. It hangs and blocks a worker. The default suspend works.

## How to confirm it is fixed

1. `atelet` uploads the waiting snapshots by itself. The overdue number returns
   to 0, in our test within 30 seconds. The alert clears within about a minute.
2. No actor is stuck in `SUSPENDING`:
   `kubectl ate get actors -a ate-demo-parking`.

## If this doesn't work

- The storage is ready, but snapshots stay overdue: read
  `kubectl -n ate-system logs daemonset/atelet --all-containers --tail=50`.
