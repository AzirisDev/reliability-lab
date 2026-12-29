# Postmortem: the snapshot storage was down

Planned failure test on 28 December 2026.

**Summary:** I stopped the snapshot storage (`rustfs`) for 7 min 13 s during a
load test with 6 agents. No request of the 6 agents failed, and no alert pointed
to the storage. Meanwhile, no new work was stored safely.

## Impact

- All 308 requests of the load test succeeded.
- 91.2% of wakes took under 1 second, against a target of 95%. A hanging suspend
  blocked one of the two workers.
- One test actor could not be used: it was stuck in `SUSPENDING` and answered
  `503`.
- Work of up to 9 actors existed only on the node, for up to 8 minutes. Losing
  the node would have lost it. Nothing was lost in this test.

## Timeline (UTC)

| Time | Event |
|---|---|
| 15:30:07 | Storage stopped |
| 15:30:08 | A `--mode=sync` suspend starts and hangs |
| 15:31:08 | The test script gives up on it after 60 s |
| 15:31:25 | SLO 2 alert pending |
| 15:32:25 | SLO 2 alert firing, because of the blocked worker |
| 15:33:55 | SLO 2 alert back to normal, **storage still down** |
| 15:34:47 | First check that shows overdue snapshots: 6 actors |
| 15:36:18 | First check that shows a failed upload |
| 15:37:20 | Storage running again |
| 15:37:50 | All waiting snapshots uploaded |

![Dashboard during the storage outage](../docs/images/storage-down-dashboard.png)

Times on the dashboard are UTC+5.

## What happened to each kind of suspend

| During the outage | Result |
|---|---|
| Suspend with `--mode=sync` | Hung for at least 60 s, blocked its worker, and the actor could not be used |
| Default suspend | Reported success at once |
| Waking an actor after a default suspend | Worked, from the copy on the node |
| A new actor | Worked |

## Cause

The default suspend saves to the node first and uploads about 5 minutes later.
So a storage outage changes nothing that users notice. A sync suspend waits for
the upload, which could not finish.

## What went well

- Agents kept working for the whole outage.
- After the storage was back, everything was uploaded without help, within 30 s.

## What went badly

- **Nobody would have known.** The only alert was about slow wakes, and it
  cleared while the storage was still down.
- Default suspends reported success, although the work was not stored safely.
- The numbers that show the problem exist (`atelet_snapshot_undurable_age_max`,
  `atelet_snapshot_upload_overdue_actors`), but were not on the dashboard and
  had no alert.
- The dashboard showed 100% for SLO 1, although one request had failed.
  Prometheus cannot see the very first failure of a new kind, because it only
  measures the increase of a counter that already exists.

## Actions

- [x] Write a runbook: [storage down](../runbooks/storage-down.md)
- [x] Alert when a snapshot has not reached the storage for more than 6 minutes:
      [tested, fires after 6 min 26 s](../docs/improvement.md)
- [x] Put the age of the oldest unsafe snapshot on the dashboard
