# Improvement: noticing that work is not being saved

| | Before | After |
|---|---|---|
| Alert that names the storage problem | None. 7 min 13 s outage, not detected | **Fired after 6 min 26 s** |
| Clears after the storage is back | - | 42 s |
| False alarms in a healthy 10-minute run | - | 0 |

## The problem

In the [storage test](../postmortems/2026-12-28-storage-down.md), the snapshot
storage was down for 7 minutes. All requests of the load test succeeded, and
suspends reported success, but new work existed only on the node. Only the alert
for slow wakes fired, and it cleared while the storage was still down.

## The change

One new alert and one dashboard panel, both for the age of the oldest snapshot
that is not in the storage yet (`atelet_snapshot_undurable_age_max_seconds`).
Substrate already reported this number, but nobody was looking at it.

The alert fires above **6 minutes**. Uploads normally start 5 minutes after a
suspend, so in a healthy system the age climbs to 5 minutes and drops to 0.

## The test, 29 December 2026

First a healthy run of 10 minutes with 6 agents: the age reached 5 minutes twice
and the alert stayed quiet. Then the same outage as before, with the same script
(`scripts/break-storage.sh`) and the same load:

| Time (UTC) | Event |
|---|---|
| 10:04:30 | Storage stopped |
| 10:10:26 | Storage alert pending |
| 10:10:56 | Storage alert firing |
| 10:11:44 | Storage running again |
| 10:12:26 | Storage alert back to normal |

![Storage alert history](images/storage-alert-history.png)

![Dashboard during the test](images/storage-alert-dashboard.png)

Times in the pictures are UTC+5. The new panel is at the bottom right.

## What this does not solve

- 6 minutes is slow. Most of it is the normal 5-minute upload delay. A shorter
  delay (`--snapshot-upload-delay`) would make the alert faster and reduce the
  work at risk, but cause more uploads. I have not tested that.
- The alert tells someone, but work is still at risk until the storage is back.
- A suspend with `--mode=sync` still hangs during an outage and blocks a worker.
- One outage was tested. The time to detect it depends on how old the unsaved
  work already is when the storage fails.
