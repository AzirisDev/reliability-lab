#!/usr/bin/env bash
# Run one PromQL query and print one line per result.
# Needs: kubectl port-forward -n otel-system svc/prometheus 9090:9090
set -euo pipefail
curl -sS "${PROM_URL:-http://localhost:9090}/api/v1/query" --data-urlencode "query=$1" |
python3 -c '
import json, sys
r = json.load(sys.stdin)
if r["status"] != "success":
    sys.exit("query failed: " + r.get("error", "unknown error"))
if not r["data"]["result"]:
    print("(no data)")
for s in r["data"]["result"]:
    labels = " ".join(k + "=" + v for k, v in sorted(s["metric"].items()))
    print(format(float(s["value"][1]), ".3f"), labels)
'
