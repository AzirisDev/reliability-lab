# Runbook: a crashed actor after a worker died

**Alert or symptom:** "SLO 1: too many requests fail" is firing, and requests to
some actors return `503` with `got: ACTOR_STATE_CRASHED`.

**What users see:** every request to a crashed actor fails at once. Other
actors keep working. It does not recover by itself.

## Check first

```bash
source ~/reliability-lab/lab.env
kubectl ate get actors -a ate-demo-parking | grep CRASHED
kubectl get pods -n ate-demo-parking
```

- **Crashed actors are listed:** continue below.
- **None are listed:** this is a different problem. Look at the dashboard:
  "Worker CPU booked" close to 100% means there is too much load.
- **Worker pods are not `Running`:** Kubernetes should replace them by itself.
  If it does not, fix that first, or the actor has nowhere to run.

## How to fix

Revert each crashed actor to its last snapshot in object storage:

```bash
kubectl ate revert actor <name> -a ate-demo-parking
```

**This loses work.** Everything since that snapshot is gone. After a default
suspend, the snapshot is only uploaded about 5 minutes later, so the actor can
even start again from zero. Tell its user.

Only revert actors that are `CRASHED`. The command also works on running actors
and would throw away their current work.

## How to confirm it is fixed

1. `kubectl ate get actors -a ate-demo-parking` shows the actor as `SUSPENDED`.
   That is normal: the next request wakes it.
2. A request to the actor is answered.
3. The alert returns to normal in about 2 minutes.

## If this doesn't work

- The actor crashes again: read `kubectl logs -n ate-system deployment/ate-api-server`
  and look for the actor's name.
- Many actors crash at once: check the node and `atelet` with
  `kubectl get pods -A -o wide | grep -v Running`.
