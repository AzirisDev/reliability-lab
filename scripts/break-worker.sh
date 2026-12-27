#!/usr/bin/env bash
# Failure test A: kill the worker under a running actor.
# Usage: scripts/break-worker.sh default|sync
# Counts to 5, suspends (in the given mode), counts to 8, then kills the worker
# and sends a request every second until the actor answers again.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./lab.env
export PATH="$PATH:$HOME/go/bin"

MODE="${1:?usage: scripts/break-worker.sh default|sync}"
case "$MODE" in
  default) FLAGS=() ;;
  sync) FLAGS=(--mode=sync) ;;
  *) echo "mode must be default or sync" >&2; exit 1 ;;
esac
SPACE=ate-demo-parking
ACTOR="crash-$MODE"
PORT=18900
mkdir -p results/failures
LOG="results/failures/worker-$MODE-$(date -u +%Y%m%dT%H%M%SZ).log"
exec > >(tee "$LOG") 2>&1

say() { echo "$(date -u +%H:%M:%S)  $*"; }
field() { kubectl-ate get actor "$ACTOR" -a "$SPACE" 2>/dev/null | awk -v c="$1" 'NR==2 {print $c}'; }
ask() { curl -s -m 8 "http://127.0.0.1:$PORT/"; }
count() { sed -n 's/^preserved memory count: \([0-9]*\).*/\1/p'; }

kubectl-ate delete actor "$ACTOR" -a "$SPACE" >/dev/null 2>&1 || true
kubectl-ate create actor "$ACTOR" -a "$SPACE" --template parking >/dev/null 2>&1
kubectl-ate proxy actor "$ACTOR" "$PORT:80" -a "$SPACE" >/dev/null 2>&1 &
PROXY=$!
trap 'kill $PROXY 2>/dev/null || true; kubectl-ate suspend actor "$ACTOR" -a "$SPACE" >/dev/null 2>&1 || true' EXIT
trap 'exit 130' INT TERM
sleep 3

for _ in 1 2 3 4 5; do last="$(ask | count)"; done
say "counted to $last"
kubectl-ate suspend actor "$ACTOR" -a "$SPACE" "${FLAGS[@]}" >/dev/null 2>&1
say "suspended (mode: $MODE)"
for _ in 1 2 3; do last="$(ask | count)"; done
say "woke up and counted to $last"
[ "$last" = 8 ] || { say "expected 8, stopping without breaking anything"; exit 1; }

POD="$(field 5)"
say "BREAK: killing worker $POD"
kubectl delete pod -n "${POD%/*}" "${POD#*/}" --grace-period=0 --force >/dev/null 2>&1
broken=$(date +%s)
say "sending a request every second until the actor answers again"

previous=""
crashed=""
while true; do
  if (($(date +%s) - broken > 900)); then
    say "no answer for 15 minutes, giving up"; exit 1
  fi
  reply="$(curl -s -m 8 -w '\n%{http_code}' "http://127.0.0.1:$PORT/" || true)"
  code="${reply##*$'\n'}"
  body="$(head -1 <<<"$reply" | cut -c1-150)"
  now="$(count <<<"$reply")"
  [ -n "$now" ] && break
  state="$(field 4)"
  line="user sees HTTP $code: $body | actor: ${state#ACTOR_STATE_}"
  if [ "$line" != "$previous" ]; then say "$line"; previous="$line"; fi
  if [ "$state" = ACTOR_STATE_CRASHED ] && [ -z "$crashed" ]; then
    crashed=$(($(date +%s) - broken))
    say "marked as CRASHED after ${crashed}s. Your turn: recover it in another window."
  fi
  sleep 1
done
say "RECOVERED: the actor answers with $now"
echo
echo "mode:               $MODE"
echo "down for:           $(($(date +%s) - broken))s"
echo "count before crash: $last"
echo "count after:        $now (includes the request that woke it)"
echo "counts lost:        $((last - now + 1))"
echo "saved to $LOG"
