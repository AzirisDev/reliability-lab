#!/usr/bin/env bash
# Kill a worker while one of the load test agents is running on it.
set -euo pipefail
source "$(dirname "$0")/../lab.env"
SPACE=ate-demo-parking
while true; do
  read -r name pod < <(kubectl ate get actors -a "$SPACE" 2>/dev/null |
    awk '$4 == "ACTOR_STATE_RUNNING" && $2 ~ /^p[0-9]+$/ {print $2, $5; exit}') || continue
  kubectl delete pod -n "${pod%/*}" "${pod#*/}" --grace-period=0 --force >/dev/null 2>&1
  echo "$(date -u +%H:%M:%S)  killed ${pod#*/}, it was running $name"
  sleep 2
  crashed="$(kubectl ate get actors -a "$SPACE" 2>/dev/null | awk '$4 == "ACTOR_STATE_CRASHED" {print $2}')"
  if [ -n "$crashed" ]; then
    echo "$(date -u +%H:%M:%S)  crashed actors: $crashed"
    exit 0
  fi
  echo "$(date -u +%H:%M:%S)  $name was suspended just in time, trying again"
done
