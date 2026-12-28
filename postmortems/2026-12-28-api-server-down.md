# Postmortem: the API server was down

Planned failure test on 28 December 2026.

**Summary:** I stopped both copies of `ate-api-server` during a load test with 6
agents. Every request failed until I started them again, 1 min 46 s in total.
The alert noticed after 1 min 33 s.

## Impact

- 39 of 235 requests failed in the 8-minute test. Success was 83.4%, against a
  target of 99%.
- All users were affected at the same time. Each waited about 5 seconds and then
  got a `503`.
- No actor crashed.

## Timeline (UTC)

| Time | Event |
|---|---|
| 14:53:37 | Both copies stopped |
| 14:54:10 | SLO 1 alert pending |
| 14:55:10 | SLO 1 alert firing |
| 14:55:14 | Start command for 2 copies |
| 14:55:23 | Both copies ready |
| 14:57:40 | SLO 1 alert back to normal |

| Measure | Time |
|---|---|
| Failure to alert | 1 min 33 s |
| Alert to fix | 4 s (I was watching) |
| Fix to ready | 9 s |
| Total outage | 1 min 46 s |

![Dashboard with two outages](../docs/images/api-down-dashboard.png)

Times on the dashboard are UTC+5. The first outage, at 19:47, was a separate
1-minute test. This one starts at 19:53.

## Cause

The router does not remember where actors run. It asks the API server on every
request, even when the actor is already awake. So the API server is needed for
all traffic, not only for waking actors.

## Losing one copy or all copies

| Test | What users saw |
|---|---|
| 1 of 2 copies killed, 6 agents | Nothing: 93 of 93 requests worked, slowest 0.93 s. A new copy was ready within 20 s. |
| Both stopped, actor asleep | `503` after 5 s |
| Both stopped, actor awake | `503` after 5 s, although the actor was still running |

After a separate 1-minute outage, both actors answered again 8 seconds after
the start command.

## What went well

- Two copies are enough to survive the loss of one without any errors.
- The dashboard pointed to the cause: `unavailable`, not `no_capacity`.
- Recovery was quick and needed no work on the actors.

## What went badly

- With everything down, the alert was only 6 seconds faster than when 1 of 6
  agents was down (1 min 39 s). One minute of that is a fixed wait.
- I expected awake actors to keep answering. They did not.
- Actors could not be suspended during the outage, so they kept their workers.
- Both copies run on the same node here, so losing that node would stop both.

## Actions

- [x] Write a runbook: [API server down](../runbooks/api-server-down.md)
- [ ] Add a faster alert for severe failures, without the 1-minute wait
- [ ] In a real cluster, put the copies on different nodes
