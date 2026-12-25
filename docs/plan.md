# Reliability lab for Agent Substrate

Portfolio project plan, saved 23 December 2026.
Status: **phase 4 done.**

To continue in a new session, attach this file and say:
"Read this plan and guide me through phase 1, one step at a time."

## The project in short

Run Agent Substrate as if real users depended on it. Set reliability targets, overload it, break it on purpose, fix what is weak and publish the evidence.

**The question to answer:** how many agents can share a worker before users notice, and how quickly can I recover when something breaks?

**Why this project first:** it is the smallest of my four ideas and the closest to daily DevOps/SRE work. Its dashboards and load tests can later measure the idle controller (`idle-controller.md`).

## How Substrate works, in one minute

- An **actor** is one agent. It sleeps as a snapshot in storage.
- A **worker** is a pod that is always running and ready to load actors.
- A request for a sleeping actor **resumes** it on a worker.
- If no worker has room, the router holds the request for up to 5 seconds by default (**parking**), then returns a 503.
- Substrate does **not** suspend idle actors by itself. My test has to call suspend, or the workers fill up and stay full.

| Component | Job | Copies by default |
|---|---|---|
| `atenet-router` | Receives requests and wakes actors | 1 |
| `ate-api-server` | Tracks actors and picks workers | 2 |
| `atelet` | Node helper that moves snapshots | 1 per node |
| Worker pods | Run the actors | 2 in the parking demo |
| PostgreSQL | Stores actor state | in the cluster on kind |
| `rustfs` | Stores snapshots on kind (S3-compatible) | 1 |

## Finish line for version 1

Version 1 is done when the public repo has:

- [ ] Two SLOs with a dashboard
- [ ] One alert that I have seen fire and clear
- [ ] One capacity graph with a clear recommendation
- [ ] Three failure tests, each with a runbook and a postmortem
- [ ] One improvement with before and after numbers
- [ ] A README that a stranger can follow

Don't add anything else before this is published.

## Phase 1: Get it running

- [x] Create the repo and commit this plan
- [x] Install Substrate on kind (commands at the end)
- [x] Run the counter demo: send requests, suspend, resume, check the count continues
- [x] Run the parking demo with 4 actors on 2 workers
- [x] Write one script that creates the lab and one that deletes it
- [x] Write down the Substrate commit, Kubernetes version, CPU and memory used

**Done when:** I can delete everything and rebuild it with one command.
**Learn:** what each component does, in my own words.

## Phase 2: See what is happening

- [x] Open the Prometheus that the kind install already includes
- [x] Add Grafana with the dashboard stored as code
- [x] Find the metrics below and write down their exact names in my cluster
- [x] Build one dashboard: requests, failures, wake time, workers in use, parked requests

| Question | Metric to look for |
|---|---|
| Did requests succeed, and how long did routing take? | `atenet.router.route.duration` |
| Are workers full? | `ate.workerpool.workers` |
| How long do suspend and resume take? | `ate.actor.lifecycle.operation.duration` |
| Are requests waiting? | `atenet.router.parking.active` and `atenet.router.parking.wait.duration` |
| Are actors crashing? | `ate.actor.crashes` |

Prometheus may show these names with a unit such as `_seconds` added, or with underscores instead of dots.

**Known limits of the built-in Prometheus**

- It loses its data when its pod restarts.
- It doesn't show metrics from `atecontroller` or the workers, including `ate.workerpool.desired_workers`.

**Done when:** I can look at the dashboard and say whether the system is healthy.

## Phase 3: Set targets

Starting targets. Change them after a baseline test, and write down why.

| SLO | Starting target | Measured from |
|---|---|---|
| Requests reach their actor | 99% | Router results with outcome `ok`, divided by all valid requests |
| Sleeping actors wake quickly | 95% under 1 second | Route time where `ate.router.resume` is `triggered` |

- [x] Run a light baseline test and record normal values
- [x] Decide which outcomes count as failures (at least `no_capacity`, `unavailable`, `timeout` and `resume_error`) and which don't (such as `cancelled`)
- [x] Write the SLO document: target, reason, error budget
- [x] Add one alert for "using up the error budget too fast"
- [x] Trigger the alert on purpose and take a screenshot

**Notes**

- The repo has sample rules in `docs/examples/gmp-alerting-rules.yaml`. They are written for Google's managed Prometheus, so labels and metric names need changes.
- The docs warn that the sample capacity alert overcounts failures, because one parked request can retry about 20 times. That is why my SLO uses the **router** metric.
- Normal SLO windows are about 30 days. For the lab I will use short windows and say so in the write-up.

**Done when:** I can explain what each target means for a user.

## Phase 4: Find the limit

- [x] Start with the repo's `demos/parking/load.sh`
- [x] Write a k6 test that sends requests to many actors
- [x] Add a small script that suspends actors after they answer
- [x] Keep 2 workers and raise the actors: 2, 4, 8, 16, 32
- [x] Repeat the tests near the limit (8 agents: 3 runs, 5 to 7 agents: 2 runs)
- [x] Pick the largest size that still meets both SLOs

| Actors | Workers | Success rate | Wake p95 | Longest wait | Meets SLO? |
|---|---|---|---|---|---|
| 2 | 2 | | | | |
| 4 | 2 | | | | |
| 8 | 2 | | | | |
| 16 | 2 | | | | |
| 32 | 2 | | | | |

Then change **one thing at a time** and compare: worker count, parking time (`--parked-request-budget`), and parking switched off (`--parked-request-max=0`).

**Watch out:** the load generator and the cluster share one machine. If the laptop's CPU is full, I'm measuring the laptop, not Substrate. Record host CPU in every test.

**Done when:** I can say "use N actors per worker for this workload, because...".

## Phase 5: Break it

Use this order every time:

1. Write down what I expect to happen
2. Start steady load
3. Break one thing and note the time
4. Watch: did an alert fire, and what did users see?
5. Recover and note the time
6. Write the runbook and the postmortem

### Test A: a worker disappears

- **Break:** force-delete a worker pod while it runs an actor.
  A normal delete gives actors 30 minutes to be suspended, so use `--grace-period=0 --force`.
- **Expect:** the actor becomes `CRASHED` and loses everything since its last snapshot.
- **Recover:** `kubectl ate revert actor <name> -a <atespace>`, then send a request.
- **Measure:** time to recover, and how many counts were lost.
- **Compare:** the default suspend and `--mode=sync` before the crash.

### Test B: the API server is down

- **Break 1:** delete one of the two `ate-api-server` pods.
- **Break 2:** scale the deployment to 0.
- **Expect:** losing one copy is barely visible. With none, sleeping actors can't wake. Find out what happens to actors that are already awake.
- **Measure:** failed requests, and time until normal after scaling back.

### Test C: snapshot storage is down

- **Break:** scale `rustfs` to 0. First check whether its data survives a restart; if not, use a lab I can throw away.
- **Expect:** suspend with `--mode=sync` fails. The default suspend may look fine while its upload is stuck.
- **Measure:** how long the problem stays hidden, and which metric shows it first.

### Stretch test D: the blind spot

The project's SLO guide says that when `atelet` becomes unreachable, **no metric changes** until something tries to use it (as of October 2026).

- **Do:** stop `atelet`, confirm the blind spot, then build a small probe that wakes a test actor every minute and alerts on failure.
- **Why it matters:** this finds and closes a real monitoring gap, not just a textbook failure. It could be the best story in the project.

## Phase 6: Improve one thing

- [ ] Choose the weakest result from phases 4 and 5
- [ ] Fix it: for example, more router copies, a better parking limit, a faster runbook or the probe
- [ ] Repeat the same test and compare

**Done when:** I have one honest before/after number.

## Phase 7: Publish

- [ ] README: the question, a diagram, main results, how to run it
- [ ] Capacity report with one graph
- [ ] SLO document, 3 runbooks and 3 postmortems
- [ ] A short video: break something, see the alert, recover
- [ ] A section called "What this lab doesn't prove"

### Suggested repo layout

```text
reliability-lab/
  README.md
  scripts/        create, delete, load and break scripts
  load/           k6 tests
  monitoring/     dashboards and alert rules
  docs/slo.md
  docs/capacity.md
  runbooks/
  postmortems/
  results/        raw data from each test
```

### Runbook template

```text
Alert or symptom:
What users see:
Check first:
How to fix:
How to confirm it is fixed:
If this doesn't work:
```

### Postmortem template

```text
Summary:
Impact (failed requests, minutes, state lost):
Timeline:
Cause:
How it was detected:
What went well / badly:
Actions to prevent it:
```

## After version 1

- Deploy the monitoring with Flux
- Run a short load test in CI
- Use more than one node and test losing a whole node (the default kind cluster has one)
- Build the idle controller and measure it with this lab

## Setup commands

Needs Go, kubectl and Docker with buildx. From the official docs; I have not run these yet.

```bash
# Install
git clone https://github.com/agent-substrate/substrate.git
cd substrate
hack/create-kind-cluster.sh
export ATE_INSTALL_KIND=true
go run ./cmd/ate-setup deploy ate-system \
  --credential-provider='{"name":"k8s.io"}' \
  --ingress-allowed-spiffe-ids=spiffe://cluster.local/ns/ate-system/sa/atenet-client
go install ./cmd/kubectl-ate

# Parking demo: 4 actors on 2 workers
go run ./cmd/ate-setup deploy demo parking
for id in p1 p2 p3 p4; do
  kubectl ate create actor "$id" --atespace ate-demo-parking --template parking
done
./demos/parking/load.sh

# Look at it
kubectl ate get workers
kubectl ate get actors -a ate-demo-parking
kubectl port-forward -n otel-system svc/prometheus 9090:9090

# Remove everything
./hack/delete-kind-cluster.sh
```

**Requirements**

- Kubernetes 1.37+, or 1.36 with extra feature gates (the kind script sets them)
- Linux kernel 6.7+, or 6.6.23+ on the 6.6 line
- Start on kind. The install guide doesn't mention k3s.
- I found no stated minimum memory. The parking demo's 2 workers reserve 1 GiB each, on top of the platform, so the 4 GB PC is a poor choice.

## Decisions to make at the start

- Lab machine: Dell PC, 8 CPUs, 14 GB RAM, Ubuntu 26.04, kernel 7.0.
- Substrate version: pinned to release `v1.1.0`.
- Public repo from day one, or after phase 3?

## Links

- Repository: https://github.com/agent-substrate/substrate
- SLO guide: https://github.com/agent-substrate/substrate/blob/main/docs/guides/slos-and-alerts.md
- Sample alert rules: https://github.com/agent-substrate/substrate/blob/main/docs/examples/gmp-alerting-rules.yaml
- Metrics guide: https://github.com/agent-substrate/substrate/blob/main/docs/guides/observability.md
- Parking demo: https://github.com/agent-substrate/substrate/tree/main/demos/parking
- Google SRE workbook, alerting on SLOs: https://sre.google/workbook/alerting-on-slos/
