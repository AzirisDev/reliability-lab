# Postmortem: a worker was killed while running an actor

Planned failure test on 27 December 2026.

**Summary:** I killed one of two workers during a load test with 6 agents. The
actor on it crashed and stayed down for 2 min 16 s, until I reverted it by hand.
The alert noticed after 1 min 39 s.

## Impact

- 14 of 257 requests failed in the 8-minute test. Success was 94.55%, against a
  target of 99%.
- One user in six was affected, and for that user nothing worked. The other
  agents kept working, and SLO 2 was met (96.7% of wakes under 1 second).
- The crashed actor lost its state since its last uploaded snapshot. How much
  was not measured here, but see "How much work is lost" below.

## Timeline (UTC)

| Time | Event |
|---|---|
| 10:55:21 | Worker killed while running actor `p5` |
| 10:55:23 | `p5` seen as `CRASHED` |
| 10:56:00 | SLO 1 alert pending |
| 10:57:00 | SLO 1 alert firing |
| 10:57:37 | `p5` reverted by hand |
| 10:59:30 | SLO 1 alert back to normal |

| Measure | Time |
|---|---|
| Failure to alert | 1 min 39 s |
| Alert to recovery command | 37 s |
| Failure to recovery command | 2 min 16 s |

## Cause

A running actor exists only in the memory of its worker. When the worker dies,
Substrate marks the actor as `CRASHED` and waits for someone to call `revert`.
Kubernetes replaces the worker, but nothing recovers the actor.

## How much work is lost

Two separate tests: count to 5, suspend, wake, count to 8, kill the worker.

| Suspend mode | Count before | State after revert | Counts lost |
|---|---|---|---|
| `--mode=sync` | 8 | 5 | 3 |
| default | 8 | 0 | 8 |

A sync suspend uploads the snapshot before it returns. The default only keeps it
on the node at first and uploads it about 5 minutes later. Until then, a crash
can undo everything, although the suspend was reported as successful.

## What went well

- The alert fired, and only for the SLO that was broken.
- Only the actor on the killed worker was affected.
- Recovery was one command.

## What went badly

- Recovery needed a person. At night, the user would have waited much longer.
- The alert says that requests fail, but not that an actor has crashed.
- I expected the actor to come back by itself with all its data. Both were wrong.

## Actions

- [x] Write a runbook: [crashed actor](../runbooks/crashed-actor.md)
- [ ] Use `--mode=sync` for actors whose work must not be lost, and measure how
      much slower it is
- [ ] Alert on crashed actors directly (`ate_actor_crashes`)
- [ ] Consider reverting crashed actors automatically, where losing recent work
      is acceptable
