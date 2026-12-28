#!/usr/bin/env bash
# Failure test B: stop every copy of ate-api-server for a while.
# Usage: scripts/break-api.sh [OUTAGE_SECONDS]
# Watches two actors, one awake and one asleep, with a request every second.
# The API server is started again at the end, also after Ctrl+C.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./lab.env
export PATH="$PATH:$HOME/go/bin"

OUTAGE="${1:-60}"
SPACE=ate-demo-parking
mkdir -p results/failures
LOG="results/failures/api-down-$(date -u +%Y%m%dT%H%M%SZ).log"
exec > >(tee "$LOG") 2>&1
TMP="$(mktemp -d)"
pids=()

say() { echo "$(date -u +%H:%M:%S)  $*"; }
api() { kubectl -n ate-system "$@"; }
cleanup() {
  [ "${#pids[@]}" -gt 0 ] && kill "${pids[@]}" 2>/dev/null
  api scale deployment ate-api-server --replicas=2 >/dev/null
  api rollout status deployment/ate-api-server --timeout=3m >/dev/null
  for a in api-awake api-asleep; do
    kubectl-ate suspend actor "$a" -a "$SPACE" >/dev/null 2>&1 || true
  done
  rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# One request every second. Prints a line whenever the result changes.
watch_actor() {
  local name="$1" port="$2" previous="" reply code secs body line
  while true; do
    reply="$(curl -s -m 15 -w '\n%{http_code} %{time_total}' "http://127.0.0.1:$port/" || true)"
    read -r code secs <<<"${reply##*$'\n'}"
    body="$(head -1 <<<"$reply" | cut -c1-110)"
    line="$name: HTTP $code"
    [ "$code" = 200 ] || line="$line, $body"
    if [ "$line" != "$previous" ]; then say "$line (after ${secs}s)"; previous="$line"; fi
    echo "$(date +%s) $code" >>"$TMP/$name"
    sleep 1
  done
}

port=18910
for a in api-awake api-asleep; do
  kubectl-ate delete actor "$a" -a "$SPACE" >/dev/null 2>&1 || true
  kubectl-ate create actor "$a" -a "$SPACE" --template parking >/dev/null 2>&1
  kubectl-ate proxy actor "$a" "$port:80" -a "$SPACE" >/dev/null 2>&1 &
  pids+=($!)
  port=$((port + 1))
done
sleep 3
curl -sf -m 10 http://127.0.0.1:18910/ >/dev/null || { say "the actor does not answer, stopping"; exit 1; }
say "before: api-awake is running, api-asleep is suspended"

say "BREAK: stopping all copies of ate-api-server"
api scale deployment ate-api-server --replicas=0 >/dev/null
api delete pod -l app=ate-api-server --grace-period=0 --force >/dev/null 2>&1
watch_actor api-awake 18910 & pids+=($!)
watch_actor api-asleep 18911 & pids+=($!)
sleep "$OUTAGE"

say "RECOVER: starting 2 copies again"
start=$(date +%s)
api scale deployment ate-api-server --replicas=2 >/dev/null
api rollout status deployment/ate-api-server --timeout=3m >/dev/null
say "Kubernetes reports the API server as ready, $(($(date +%s) - start))s after the start command"
for a in api-awake api-asleep; do
  for _ in $(seq 1 120); do
    awk -v s="$start" '$1 >= s && $2 == 200 {found = 1} END {exit !found}' "$TMP/$a" && break
    sleep 1
  done
  awk -v s="$start" -v a="$a" '
    $2 != 200 {bad++}
    $1 >= s && $2 == 200 && !t {t = $1 - s}
    END {printf "%s: %d of %d requests failed, answered again %s after the start command\n",
         a, bad, NR, t == "" ? "NOT" : t "s"}' "$TMP/$a"
done
echo "saved to $LOG"
