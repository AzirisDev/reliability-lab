#!/usr/bin/env bash
# Run one load test and add one line to results/capacity.csv.
# Usage: scripts/loadtest.sh ACTORS [DURATION_SECONDS]
# Optional: REST=10 AWAKE=1 (seconds)
#   CSV=results/other.csv SETUP="name"  write to another file, with a setup column
set -euo pipefail
cd "$(dirname "$0")/.."
source ./lab.env
export PATH="$PATH:$HOME/go/bin"

ACTORS="${1:?usage: scripts/loadtest.sh ACTORS [DURATION_SECONDS]}"
DURATION="${2:-60}"
REST="${REST:-10}"
AWAKE="${AWAKE:-1}"
SPACE=ate-demo-parking
K6_IMAGE=grafana/k6:2.4.0
RUN="$(date -u +%Y%m%dT%H%M%SZ)-a${ACTORS}"
CSV="${CSV:-results/capacity.csv}"
export SETUP="${SETUP:-}"
TMP="$(mktemp -d)"
mkdir -p results/raw

# Suspend every actor used here, so no worker stays busy between tests.
suspend_all() {
  for i in $(seq 1 "$ACTORS"); do
    kubectl-ate suspend actor "p$i" -a "$SPACE" >/dev/null 2>&1 || true
  done
}
pids=()
cleanup() {
  [ "${#pids[@]}" -gt 0 ] && kill "${pids[@]}" 2>/dev/null
  suspend_all
  rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

docker image inspect "$K6_IMAGE" >/dev/null 2>&1 || docker pull "$K6_IMAGE"

echo "== preparing $ACTORS actors"
for i in $(seq 1 "$ACTORS"); do
  kubectl-ate get actor "p$i" -a "$SPACE" >/dev/null 2>&1 ||
    kubectl-ate create actor "p$i" -a "$SPACE" --template parking >/dev/null
done
suspend_all

for i in $(seq 1 "$ACTORS"); do
  kubectl-ate proxy actor "p$i" "$((18000 + i)):80" -a "$SPACE" >"$TMP/p$i.log" 2>&1 &
  pids+=($!)
done
python3 load/suspender.py >"$TMP/suspender.log" 2>&1 &
pids+=($!)
for i in $(seq 1 "$ACTORS"); do
  for _ in $(seq 1 150); do
    grep -q '^Proxying ' "$TMP/p$i.log" && continue 2
    sleep 0.2
  done
  echo "error: the proxy for p$i did not start:" >&2
  cat "$TMP/p$i.log" >&2
  exit 1
done

WORKERS="$(kubectl get workerpool parking -n "$SPACE" -o jsonpath='{.spec.replicas}')"
echo "== $ACTORS actors, $WORKERS workers, ${DURATION}s, rest ${REST}s, awake ${AWAKE}s"
vmstat -n 5 $((DURATION / 5 + 1)) >"$TMP/cpu" &
pids+=($!)
docker run --rm --network host --user "$(id -u):$(id -g)" -v "$PWD:/lab" -w /lab \
  -e ACTORS="$ACTORS" -e DURATION="$DURATION" -e REST="$REST" -e AWAKE="$AWAKE" -e RUN="$RUN" \
  "$K6_IMAGE" run --quiet --no-usage-report load/agents.js

IDLE="$(awk 'NR>3 {s+=$15; n++} END {if (n) printf "%.0f", s/n}' "$TMP/cpu")"
if [ -s "$TMP/suspender.log" ]; then
  echo "== suspend problems:"; sort "$TMP/suspender.log" | uniq -c | head -5
fi

python3 - "$CSV" "$RUN" "$ACTORS" "$WORKERS" "$REST" "$AWAKE" "$DURATION" "$IDLE" <<'PY'
import csv, json, os, sys
path, run, actors, workers, rest, awake, duration, idle = sys.argv[1:]
r = json.load(open(f"results/raw/{run}.json"))
pct = lambda a, b: round(100 * a / b, 2) if b else ""
row = {
    "run": run, "actors": actors, "workers": workers, "rest_s": rest,
    "awake_s": awake, "duration_s": duration, "requests": r["requests"], "ok": r["ok"],
    "success_pct": pct(r["ok"], r["requests"]), "under_1s": r["under_1s"],
    "under_1s_pct": pct(r["under_1s"], r["ok"]), "p50_ms": r["p50_ms"],
    "p95_ms": r["p95_ms"], "max_ms": r["max_ms"], "idle_cpu_pct": idle,
    "suspend_failed": r["suspend_failed"],
}
if os.environ["SETUP"]:
    row["setup"] = os.environ["SETUP"]
new = not os.path.exists(path)
with open(path, "a", newline="") as f:
    w = csv.DictWriter(f, row, lineterminator="\n")
    if new:
        w.writeheader()
    w.writerow(row)
print("== results")
for k, v in list(row.items())[6:]:
    print(f"{k:>16}: {v}")
PY
