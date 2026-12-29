# Capacity: how many agents can 2 workers serve?

**Use 6 agents for 2 workers**, for agents that are awake for about 1 second
and then rest for about 10. 7 was the largest size that met both targets, and
6 leaves a margin of one agent.

![Success and wake speed by number of agents](images/capacity.svg)

## The test

Each agent sends a request, stays awake for 1 second, is suspended, and rests
for about 10 seconds (5 to 15). k6 plays the agents. Each worker runs one agent
at a time. Tested on 25 December 2026 on one machine, see
[environment](environment.md). A third run with 6 agents was added on 29
December. It was the slowest of the three (95.5% under 1 second), so the margin
at 6 agents is small.

Targets: 99% of requests succeed, and 95% of wakes take under 1 second. The
times here are measured by k6, so they include slightly more than the router
metric used for the [SLOs](slo.md).

## Results with 2 workers

| Agents | Runs | Requests | Success | Wakes under 1 s | p95 per run | Meets both? |
|---|---|---|---|---|---|---|
| 4 | 1 | 67 | 100% | 98.5% | 0.29 s | Yes |
| 5 | 2 | 209 | 100% | 97.1% | 0.29-0.80 s | Yes |
| 6 | 3 | 558 | 100% | 97.0% | 0.52-0.93 s | Yes |
| 7 | 2 | 291 | 100% | 97.6% | 0.71-0.74 s | Yes |
| 8 | 3 | 465 | 100% | 92.0% | 1.21-1.30 s | No, too slow |
| 12 | 1 | 190 | 100% | 80.5% | 2.75 s | No, too slow |
| 16 | 1 | 236 | 97.9% | 70.1% | 3.28 s | No, slow and failing |
| 32 | 1 | 425 | 62.4% | 43.0% | 4.30 s | No, overloaded |

The machine was not the limit: its CPU was at least 77% idle in every run.

- **Wakes become slow long before requests fail.** At 12 agents nothing failed,
  but 1 wake in 5 took over 1 second. Watching only errors would miss this.
- **Service gets bad before the workers are full.** By calculation, 2 workers
  are busy all the time at about 17 agents. The speed target failed at 8.

## What helps when there are too many agents?

16 agents, one change at a time, one 4-minute run each:

| Setup | Requests | Success | Wakes under 1 s | Fast answers | Longest wait | Meets both? |
|---|---|---|---|---|---|---|
| Default: 2 workers, wait up to 5 s | 318 | 96.9% | 71.1% | 219 | 4.6 s | No |
| Wait up to 10 s | 323 | 99.1% | 67.8% | 217 | 8.0 s | No, too slow |
| No waiting | 359 | 60.4% | 100% | 217 | 0.3 s | No, 4 in 10 fail |
| **4 workers** | 335 | 100% | 98.5% | 330 | 1.6 s | **Yes** |

- **Waiting time does not create capacity.** With 2 workers, all three setups
  gave almost the same number of fast answers: 217 to 219. The waiting time only
  decides whether the other users get a slow answer or an error.
- **More workers fix the problem.** This was the only change that met both
  targets.
- **Read both targets together.** Without waiting, every successful wake was
  fast, but 4 in 10 requests failed.
- **A larger pool may share better.** 4 agents per worker failed with 2 workers
  (8 agents) but passed with 4 workers (16 agents). So do not simply multiply
  this result for other pool sizes: measure them.

## Predictions, written before measuring

| Question | Azim | Claude | Measured |
|---|---|---|---|
| First tested size that misses SLO 2 | 8 | 12 | **8** |
| Largest size that passes | 6 | 6 | **7** |
| Fewest errors with 16 agents | 4 workers | - | **4 workers** |
| Fastest wakes with 16 agents | wait 10 s | - | **no waiting** (but 4 in 10 fail) |
| Does waiting 10 s help SLO 2? | yes | - | **no** |

## Limits of this result

- The agents are simulated and do almost no work. Agents that stay awake longer
  need more workers.
- With agents that never rest, 4 already missed SLO 2 (see [SLOs](slo.md)).
- Runs are short, and some sizes were tested only once. Small differences, such
  as between 5 and 6 agents, are chance.
- One machine and one Kubernetes node. A worker failure was not tested here.

Run it again with `scripts/sweep.sh`, `scripts/experiments.sh` and
`scripts/plot.py`.
