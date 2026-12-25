#!/usr/bin/env bash
# Run every size several times. Whole rounds, so that slow changes on the
# machine affect all sizes and not only one.
# Usage: SIZES="2 4 8" ROUNDS=3 DURATION=300 scripts/sweep.sh
set -uo pipefail
cd "$(dirname "$0")/.."
SIZES="${SIZES:-2 4 8 12 16 32}"
ROUNDS="${ROUNDS:-3}"
DURATION="${DURATION:-300}"

trap 'echo "stopped"; exit 130' INT TERM
for round in $(seq 1 "$ROUNDS"); do
  for size in $SIZES; do
    echo "##### round $round of $ROUNDS, $size actors, $(date -u +%H:%M:%S) UTC"
    ./scripts/loadtest.sh "$size" "$DURATION" || echo "FAILED: round $round, $size actors"
    sleep 20
  done
done
python3 scripts/summary.py
