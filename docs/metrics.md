# Metrics and what they showed

## Metrics used in this lab

| Question | Metric |
|---|---|
| Did requests succeed, and how fast? | `atenet_router_route_duration_seconds` |
| Are workers full? | `ate_worker_cpu_allocated` / `ate_worker_cpu_capacity` |
| How long do suspend and resume take? | `ate_actor_lifecycle_operation_duration_seconds` |
| Are requests waiting? | `atenet_router_parking_active`, `atenet_router_parking_wait_duration_seconds` |
| Are actors crashing? | `ate_actor_crashes` (should appear after the first crash) |

## First findings

Load: 4 constantly busy actors on 2 workers, one 180-second run.
These are early results, not a capacity recommendation.

| SLO | Target | Result |
|---|---|---|
| Requests reach their actor | 99% | 99.18% (966 of 974) |
| Wakes under 1 second | 95% | about 90% |

- **Waking is fast, waiting is slow.** A typical wake takes about 0.14 s.
  The slowest 5% take about 2 s, mostly waiting for a free worker.
- **Failures came from waiting too long.** In two earlier 30-second runs, all
  4 failed requests used up the router's 5-second waiting limit.
- **The average hid the problem.** It was under 0.5 s, while about 1 wake
  in 10 took longer than 1 s.

## Traps

- **"At capacity" does not mean full here.** `ate_workerpool_workers` counts
  actor slots, not CPU or memory. Full workers show as `partial`, so an alert
  on `at_capacity` would have stayed silent.
- **Workers can be counted twice.** Both API server replicas report every
  worker, so a plain sum shows 4 instead of 2.
- **Other traffic can mix in.** `atenet-egress` can report the route metric
  too, so queries filter for the router.
- **History is temporary.** Prometheus loses its data when its pod restarts.

## How I checked the numbers

I compared Prometheus with the load test's own results. Over two 30-second
runs, both counted 322 successful and 4 failed requests.
