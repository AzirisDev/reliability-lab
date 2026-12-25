# Alert test, 25 December 2026

Load: 4 busy actors on 2 workers for 6 minutes.

| Time (UTC) | Event |
|---|---|
| 12:01:12 | Load started |
| 12:01:50 | SLO 1 alert pending |
| 12:01:55 | SLO 2 alert pending |
| 12:02:50 | SLO 1 alert back to normal, never fired |
| 12:02:55 | SLO 2 alert firing |
| 12:07:13 | Load ended |
| 12:09:25 | SLO 2 alert back to normal |

Alert times are from Grafana's alert history (shown in UTC+5 below).

![SLO 2 alert history](images/alert-history.png)

## Findings

- The SLO 2 alert fired 1 min 43 s after the load started. One minute of that
  is the configured wait.
- It cleared 2 min 12 s after the load ended, as expected from its 2-minute
  window.
- It fired once and stayed on: no flapping.
- The SLO 1 alert was pending for 1 minute and recovered at the check where it
  would have fired. It stayed quiet for the rest of the run.
- Gap: 98.73% of requests succeeded (1868 of 1892), which misses the 99%
  target, but a burn rate of about 1.3 is below the alert limit of 1.5.
  A second, slower alert would catch this.
