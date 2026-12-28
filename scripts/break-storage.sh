#!/usr/bin/env bash
# Failure test C: stop the snapshot storage (rustfs) for a while.
# Usage: scripts/break-storage.sh [OUTAGE_SECONDS]
# Tries both suspend modes without storage, then watches how old the oldest
# snapshot is that has not reached the storage yet.
# The storage is started again at the end, also after Ctrl+C. Its data stays.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./lab.env
export PATH="$PATH:$HOME/go/bin"

OUTAGE="${1:-420}"
SPACE=ate-demo-parking
mkdir -p results/failures
LOG="results/failures/storage-down-$(date -u +%Y%m%dT%H%M%SZ).log"
exec > >(tee "$LOG") 2>&1
pids=()

say() { echo "$(date -u +%H:%M:%S)  $*"; }
start_storage() {
  kubectl -n ate-system scale deployment rustfs --replicas=1 >/dev/null
  kubectl -n ate-system rollout status deployment/rustfs --timeout=3m >/dev/null
}
cleanup() {
  [ "${#pids[@]}" -gt 0 ] && kill "${pids[@]}" 2>/dev/null
  start_storage
  for a in store-sync store-default store-new; do
    timeout 60 kubectl-ate suspend actor "$a" -a "$SPACE" >/dev/null 2>&1 || true
  done
}
trap cleanup EXIT
trap 'exit 130' INT TERM

state() {
  kubectl-ate get actor "$1" -a "$SPACE" 2>/dev/null |
    awk 'NR == 2 {sub("ACTOR_STATE_", "", $4); print $4}'
}
# One request: prints the counter or the error.
ask() {
  local reply code
  reply="$(curl -s -m 30 -w '\n%{http_code}' "http://127.0.0.1:$1/" || true)"
  code="${reply##*$'\n'}"
  if [ "$code" = 200 ]; then
    sed -n 's/^preserved memory count: \([0-9]*\).*/count \1/p' <<<"$reply"
  else
    echo "HTTP $code, $(head -1 <<<"$reply" | cut -c1-200)"
  fi
}
try_suspend() {
  local actor="$1" begin out; shift
  begin=$(date +%s)
  if out="$(timeout 60 kubectl-ate suspend actor "$actor" -a "$SPACE" "$@" 2>&1)"; then
    say "$actor: suspend reported SUCCESS after $(($(date +%s) - begin))s, state $(state "$actor")"
  else
    say "$actor: suspend FAILED after $(($(date +%s) - begin))s, state $(state "$actor")"
    grep -v '^Warning' <<<"$out" | cut -c1-300 || true
  fi
}
# One number from Prometheus, through the Kubernetes API.
metric() {
  local q
  q="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$1")"
  kubectl get --raw "/api/v1/namespaces/otel-system/services/prometheus:9090/proxy/api/v1/query?query=$q" 2>/dev/null |
    python3 -c '
import json, sys
r = json.load(sys.stdin)["data"]["result"]
print(round(float(r[0]["value"][1])) if r else "no data")' || echo "no data"
}

port=18920
for a in store-sync store-default; do
  kubectl-ate delete actor "$a" -a "$SPACE" >/dev/null 2>&1 || true
  kubectl-ate create actor "$a" -a "$SPACE" --template parking >/dev/null 2>&1
  kubectl-ate proxy actor "$a" "$port:80" -a "$SPACE" >/dev/null 2>&1 &
  pids+=($!)
  port=$((port + 1))
done
sleep 3
port=18920
for a in store-sync store-default; do
  for _ in 1 2 3; do last="$(ask "$port")"; done
  if ! kubectl-ate suspend actor "$a" -a "$SPACE" --mode=sync >/dev/null 2>&1; then
    say "$a: could not be suspended before the test, stopping"; exit 1
  fi
  say "$a: $last, safely stored, $(state "$a")"
  port=$((port + 1))
done

say "BREAK: stopping the snapshot storage"
kubectl -n ate-system scale deployment rustfs --replicas=0 >/dev/null
kubectl -n ate-system delete pod -l app=rustfs --grace-period=0 --force >/dev/null 2>&1 || true
broken=$(date +%s)

echo "--- suspend with --mode=sync"
say "store-sync: $(ask 18920)"
try_suspend store-sync --mode=sync
say "store-sync, next request: $(ask 18920), state $(state store-sync)"
timeout 60 kubectl-ate suspend actor store-sync -a "$SPACE" >/dev/null 2>&1 || true

echo "--- suspend the default way"
say "store-default: $(ask 18921)"
try_suspend store-default
say "store-default, next request: $(ask 18921), state $(state store-default)"
try_suspend store-default

echo "--- a brand-new actor, created during the outage"
kubectl-ate delete actor store-new -a "$SPACE" >/dev/null 2>&1 || true
kubectl-ate create actor store-new -a "$SPACE" --template parking >/dev/null 2>&1 || say "store-new: create FAILED"
kubectl-ate proxy actor store-new 18922:80 -a "$SPACE" >/dev/null 2>&1 &
pids+=($!)
sleep 3
say "store-new, first request: $(ask 18922), state $(state store-new)"
timeout 60 kubectl-ate suspend actor store-new -a "$SPACE" >/dev/null 2>&1 || true

echo "--- waiting: snapshots should be uploaded about 5 minutes after a suspend"
while (($(date +%s) - broken < OUTAGE)); do
  say "oldest snapshot not in storage: $(metric 'max(atelet_snapshot_undurable_age_max_seconds)')s, actors overdue: $(metric 'sum(atelet_snapshot_upload_overdue_actors)'), failed uploads: $(metric 'sum(atelet_snapshot_upload_duration_seconds_count{error_type!=""})')"
  sleep 30
done

say "RECOVER: starting the storage again"
start_storage
say "the storage is ready"
for _ in $(seq 1 20); do
  sleep 15
  overdue="$(metric 'sum(atelet_snapshot_upload_overdue_actors)')"
  say "oldest snapshot not in storage: $(metric 'max(atelet_snapshot_undurable_age_max_seconds)')s, actors overdue: $overdue"
  [ "$overdue" = 0 ] && break
done
echo "saved to $LOG"
