# Reliability lab for Agent Substrate

I built this project to understand
[Agent Substrate](https://github.com/agent-substrate/substrate): an open source
system that lets a few Kubernetes pods serve many AI agents, by putting agents
to sleep when they have nothing to do. I ran it on my home server as if real
users depended on it: I set targets, overloaded it, broke it on purpose and
fixed a weakness I found.

**The question:** how many agents can share a worker before users notice, and
how quickly can I recover when something breaks?

## Results

| Question | Answer |
|---|---|
| How many agents can 2 workers serve? | [**6**](docs/capacity.md), if each works for 1 second and rests for about 10 |
| What do users notice first? | Slow answers, long before errors |
| A worker dies | [1 agent down for 2 min 16 s](postmortems/2026-12-27-worker-killed.md), until reverted by hand. With the default suspend it can lose all its work. |
| The API server is down | [Every request fails](postmortems/2026-12-28-api-server-down.md), also for agents that are already awake. Fixed after 1 min 46 s. |
| The snapshot storage is down | [Users see no errors](postmortems/2026-12-28-storage-down.md), but new work is not stored safely |
| What did I improve? | [The storage outage was never detected. Now an alert fires after 6 min 26 s.](docs/improvement.md) |

![Success and wake speed by number of agents](docs/images/capacity.svg)

**The finding that surprised me most:** letting requests wait longer does not
help. With 2 overloaded workers, waiting up to 10 seconds, 5 seconds or not at
all gave the same number of fast answers: 217 to 219. It only decides whether
the other users get a slow answer or an error.

## How it works

```mermaid
flowchart LR
  user([User]) --> router[Router<br/>atenet-router]
  router -->|"where is this agent?<br/>asked on every request"| api["API server<br/>ate-api-server (2 copies)"]
  api --> db[(PostgreSQL)]
  router --> w1[Worker 1]
  router --> w2[Worker 2]
  api -->|wake or suspend| atelet[Node helper<br/>atelet]
  atelet --> w1
  atelet --> w2
  atelet <-->|snapshots| store[(Storage<br/>rustfs)]
  router -.->|metrics| prom[Prometheus]
  api -.-> prom
  atelet -.-> prom
  prom --> grafana[Grafana<br/>dashboard and 3 alerts]
```

An agent (called an *actor*) sleeps as a snapshot. When a request arrives, it is
loaded onto a free worker. If all workers are busy, the router lets the request
wait for up to 5 seconds and then returns a `503`.

## Targets and alerts

| Target | How it is measured |
|---|---|
| 99% of requests reach their agent | Result of each request at the router |
| 95% of sleeping agents wake in under 1 second | Time at the router, waiting included |

Two alerts fire when the [error budget](docs/slo.md) is used up too fast. The
third watches for work that has not reached the storage. I have seen all three
fire and clear.

![Dashboard during a storage outage](docs/images/storage-alert-dashboard.png)

The dashboard during the storage outage. Requests look fine, but at the bottom
right the age of unsaved work passes the 6-minute limit.

## Run it yourself

You need Linux on x86-64 with kernel 6.7 or newer, 8 CPUs, about 8 GB of free
memory and 30 GB of free disk. My machine is described in
[environment](docs/environment.md). Install Docker with buildx, Go 1.27.5 or
newer, kubectl, git, curl and Python 3, and add `$HOME/go/bin` to your `PATH`.

> `create.sh` replaces an existing kind cluster named `kind`.

```bash
git clone https://github.com/AzirisDev/reliability-lab.git ~/reliability-lab
cd ~/reliability-lab
source lab.env          # in every new terminal
./scripts/create.sh     # 3 minutes, the first time about 10
```

Open the dashboard at <http://localhost:3000/d/reliability-lab>:

```bash
kubectl port-forward -n monitoring svc/grafana 3000:3000
```

| Do this | Command |
|---|---|
| Load test: 6 agents for 5 minutes | `./scripts/loadtest.sh 6 300` |
| Kill a worker under a running agent | `./scripts/break-worker.sh sync` |
| Stop the API server for a minute | `./scripts/break-api.sh 60` |
| Stop the storage for 7 minutes | `./scripts/break-storage.sh` |
| Delete everything | `./scripts/delete.sh` |

`break-worker.sh` waits for you to repair the agent. The
[runbook](runbooks/crashed-actor.md) says how; the agent is called `crash-sync`.

## What is in this repo

| Folder | Content |
|---|---|
| [docs](docs) | [Targets](docs/slo.md), [capacity](docs/capacity.md), [metrics](docs/metrics.md), [alert test](docs/alert-test.md), [improvement](docs/improvement.md), [original plan](docs/plan.md) |
| [runbooks](runbooks) | What to do when an alert fires |
| [postmortems](postmortems) | What happened in each failure test |
| [monitoring](monitoring) | Grafana, dashboard and alerts as code |
| [scripts](scripts), [load](load) | Build, load and break the lab |
| [results](results) | Raw data |

## What this lab doesn't prove

- **It is one machine.** Losing a node, the network between nodes and real cloud
  storage were not tested.
- **The agents are simulated.** They count requests and do almost no work. Real
  agents stay awake longer, so 2 workers would serve fewer of them.
- **The runs are short**, 3 to 10 minutes, and most failures were tested once.
  The times are examples, not averages.
- **I knew what I was going to break**, and I was watching. Someone woken at
  night would need longer.
- **It is not a comparison** with other ways to run agents.

## How I worked

I used Claude as a guide: it suggested steps and wrote most of the scripts and
drafts. I ran every test on my own hardware and wrote down predictions before
measuring. [Several were wrong](docs/capacity.md#predictions-written-before-measuring),
and those taught me the most.
