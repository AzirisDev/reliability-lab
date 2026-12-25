# Capacity: how many agents can 2 workers serve?

## The agents in this test

Each agent sends a request, stays awake for 1 second, is suspended, and rests
for about 10 seconds (5 to 15). The result only applies to agents like these.

## Prediction, written before measuring

- One request should keep a worker busy for about 1.3 s, in a cycle of 11.3 s.
- Hard limit: 2 x 11.3 / 1.3, or about 17 agents, with the workers always busy.
- SLO 2 should fail earlier, because agents sometimes arrive together.
- My guess for the first tested size that misses SLO 2: **8 agents**.
- Claude's guess: 12 agents.

## Second prediction, after the quick look

The quick look (one 3-minute run per size) passed at 4 agents and missed SLO 2
at 8. Both our guesses for the largest size that still passes: **6 agents**.
