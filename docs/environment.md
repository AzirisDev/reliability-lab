# Lab environment

Recorded 24 December 2026.

| Item | Value |
|---|---|
| Machine | Dell mini PC, 8 CPUs, 14 GB usable RAM |
| OS | Ubuntu 26.04.1, kernel 7.0.0-44 |
| Substrate | v1.1.0 (commit 16a64bfca) |
| Kubernetes | v1.37.0, one kind node |
| Go | 1.27.5 |
| Docker | 29.1.3 |
| First Substrate install | 7m 45s |
| Full rebuild with cached builds | 2m 58s |
| Cluster at rest (one sample) | 2.5 GiB memory, about 0.7 CPU cores |

## First load tests

demos/parking/load.sh, 4 actors on 2 workers, 30 seconds.
Too short to draw conclusions from.

| Run | Requests | Succeeded | 503s | Average | Slowest |
|---|---|---|---|---|---|
| 1 | 160 | 99.4% | 1 | 0.496s | 4.59s |
| 2 (after rebuild) | 163 | 98.8% | 2 | 0.456s | 4.02s |
