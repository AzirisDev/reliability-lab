# Service level objectives

Window: rolling 1 hour. Production SLOs normally use about 30 days; this lab
only runs for short periods.

| SLO | Target | Error budget |
|---|---|---|
| 1. Requests reach their actor | 99% | 1 failed request in 100 |
| 2. Sleeping actors wake in under 1 second | 95% | 5 slow wakes in 100 |

## What they mean for a user

1. When I call my agent, the platform finds it and delivers my request.
2. When my agent was asleep, I hardly notice.

## How they are measured

Both use `atenet_router_route_duration_seconds` from the router.

- **SLO 1:** outcome `ok`, divided by all valid requests. `cancelled`,
  `not_found` and `denied` are not counted. Every other outcome is a failure,
  including `failed_precondition`, expected when an actor has crashed.
- **SLO 2:** requests that woke an actor (`ate_router_resume="triggered"`) in
  under 1 second, waiting included. Failed wakes count against SLO 1 only.

## Why these targets

| Load, 180 seconds | Success | Wakes under 1 s | Wake p95 |
|---|---|---|---|
| 2 actors on 2 workers | 100% (914 of 914) | 100% | 0.22 s |
| 4 actors on 2 workers | 99.18% (966 of 974) | about 90% | about 2 s |
| 4 actors on 2 workers, 360 seconds | 98.73% (1868 of 1892) | not recorded | not recorded |

The healthy system meets both targets easily, so I kept them. Missing SLO 2
with 4 busy actors is a capacity problem, not a reason to lower the target.

## What they do not cover

- Errors returned by the actor itself.
- A router that is completely down: it cannot report its own failures.
- Periods without traffic: there is nothing to measure.

Average idle CPU during the 2-actor baseline: 64%.
