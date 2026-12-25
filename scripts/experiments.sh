#!/usr/bin/env bash
# Change one thing at a time and compare it with the default setup.
# Usage: scripts/experiments.sh [ACTORS] [DURATION_SECONDS]
# Optional: ROUNDS=1
set -euo pipefail
cd "$(dirname "$0")/.."
source ./lab.env
ACTORS="${1:-16}"
DURATION="${2:-240}"
ROUNDS="${ROUNDS:-1}"
SPACE=ate-demo-parking
export CSV=results/experiments.csv

# Replace the parking flags of the router. Without an argument: the defaults.
set_router() {
  local now new
  now="$(kubectl -n ate-system get deployment atenet-router -o json)"
  new="$(python3 -c '
import json, sys
c = json.loads(sys.argv[1])["spec"]["template"]["spec"]["containers"]
i = [x["name"] for x in c].index("atenet-router")
args = [a for a in c[i]["args"] if not a.startswith("--parked-request-")] + sys.argv[2:]
if args != c[i]["args"]:
    print(json.dumps([{"op": "replace",
                       "path": f"/spec/template/spec/containers/{i}/args", "value": args}]))
' "$now" "$@")"
  [ -z "$new" ] && return
  kubectl -n ate-system patch deployment atenet-router --type=json -p "$new"
  kubectl -n ate-system rollout status deployment/atenet-router --timeout=3m
}
set_workers() {
  kubectl -n "$SPACE" patch workerpool parking --type=merge -p "{\"spec\":{\"replicas\":$1}}"
  sleep 5
  kubectl -n "$SPACE" rollout status deployment/parking --timeout=3m
}
restore() {
  echo "##### back to the defaults: 2 workers, normal parking"
  set_router || echo "WARNING: could not reset the router"
  set_workers 2 || echo "WARNING: could not reset the workers"
}
run() {
  echo "##### $1, $(date -u +%H:%M:%S) UTC"
  sleep 15
  SETUP="$1" ./scripts/loadtest.sh "$ACTORS" "$DURATION" || echo "FAILED: $1"
}
trap restore EXIT
trap 'exit 130' INT TERM

for _ in $(seq 1 "$ROUNDS"); do
  set_router; set_workers 2
  run "default"
  set_router --parked-request-budget=10s
  run "parking 10 s"
  set_router --parked-request-max=0
  run "parking off"
  set_router; set_workers 4
  run "4 workers"
done
python3 scripts/summary.py "$CSV"
