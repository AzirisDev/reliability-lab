# Alert test, 25 December 2026

Load: 4 busy actors on 2 workers for 6 minutes.

| Time (UTC) | Event |
|---|---|
| 12:01:12 | Load started |
| 12:02:34 | Both alerts seen as pending |
| 12:03:23 | SLO 2 alert seen firing, SLO 1 back to normal |
| 12:07:13 | Load ended |
| 12:09:25 | SLO 2 alert back to normal (from Grafana history) |

![SLO 2 alert firing](images/alert-firing.png)

## Findings

- The SLO 2 alert fired within 2 min 11 s of the load starting.
- It cleared 2 min 12 s after the load ended, as expected from its 2-minute window.
- The SLO 1 alert was pending but recovered within its 1-minute wait.
- Gap: 98.73% of requests succeeded (1868 of 1892), which misses the 99%
  target, but a burn rate of about 1.3 is below the alert limit of 1.5.
  A second, slower alert would catch this.
