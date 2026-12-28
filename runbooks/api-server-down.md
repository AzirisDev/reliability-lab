# Runbook: the API server is down

**Alert or symptom:** "SLO 1: too many requests fail" is firing, and the
dashboard shows the result `unavailable`.

**What users see:** every request to every actor fails with `503` after about 5
seconds, also for actors that are already awake. The router asks
`ate-api-server` for the actor on each request.

## Check first

The dashboard panel "Requests per second, by result" tells which problem it is:

| Result | Likely cause |
|---|---|
| `unavailable` | API server down: this runbook |
| `failed_precondition` | [Crashed actor](crashed-actor.md) |
| `no_capacity` | Too many agents, see [capacity](../docs/capacity.md) |

Gaps in "Worker CPU booked" fit too, because the API server reports that number.
Then confirm it:

```bash
source ~/reliability-lab/lab.env
kubectl -n ate-system get deployment ate-api-server
kubectl -n ate-system get pods
```

## How to fix

- **`READY` is `0/0`:** it was scaled down. Start 2 copies:

  ```bash
  kubectl -n ate-system scale deployment ate-api-server --replicas=2
  kubectl -n ate-system rollout status deployment/ate-api-server
  ```

- **Pods exist but are not ready:** read why, and check that PostgreSQL is
  running, because the API server stores its data there:

  ```bash
  kubectl -n ate-system describe pod -l app=ate-api-server | tail -30
  kubectl -n ate-system logs -l app=ate-api-server --all-containers --tail=50
  ```

- **It started after a change:** go back to the previous version with
  `kubectl -n ate-system rollout undo deployment/ate-api-server`.

Do not revert or delete actors. In our test they kept their place and answered
again as soon as the API server was back.

## How to confirm it is fixed

1. The deployment shows `2/2`.
2. The dashboard shows `ok` again and `unavailable` falls to 0.
3. The alert returns to normal in about 2 to 3 minutes.

## If this doesn't work

- The API server is ready, but requests still fail: check the router with
  `kubectl -n ate-system logs deployment/atenet-router --all-containers --tail=50`.
- Some actors stay down: look for `CRASHED` ones and use
  [that runbook](crashed-actor.md).
