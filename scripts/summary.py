#!/usr/bin/env python3
"""Add up all runs of the same setup.

Usage: scripts/summary.py [CSV]   (default: results/capacity.csv)
"""
import csv
import sys
from collections import defaultdict

path = sys.argv[1] if len(sys.argv) > 1 else "results/capacity.csv"
groups = defaultdict(list)
with open(path) as f:
    rows = list(csv.DictReader(f))
named = any(r.get("setup") for r in rows)
for r in rows:
    key = tuple(float(r[k]) for k in ("workers", "rest_s", "awake_s", "actors"))
    groups[(r.get("setup") or "", *key)].append(r)

print("| Setup " * named + "| Actors | Workers | Rest / awake | Runs | Requests | Success | Wakes under 1 s "
      "| p95 per run | Longest | Idle CPU | Meets SLOs? |")
print("|" + "---|" * (11 + named))
for (setup, workers, rest, awake, actors), runs in (
        groups.items() if named else sorted(groups.items())):
    total = lambda k: sum(int(r[k]) for r in runs)
    req, ok, fast = total("requests"), total("ok"), total("under_1s")
    success = ok / req if req else 0
    quick = fast / ok if ok else 0
    misses = [n for n, bad in (("SLO 1", success < 0.99), ("SLO 2", quick < 0.95)) if bad]
    p95 = sorted(int(r["p95_ms"]) / 1000 for r in runs)
    spread = f"{p95[0]:.2f}-{p95[-1]:.2f} s" if len(p95) > 1 else f"{p95[0]:.2f} s"
    longest = max(int(r["max_ms"]) for r in runs) / 1000
    idle = min(float(r["idle_cpu_pct"]) for r in runs)
    print(f"| {setup} " * named + f"| {actors:g} | {workers:g} | {rest:g} s / {awake:g} s | {len(runs)} | {req} "
          f"| {100 * success:.2f}% | {100 * quick:.2f}% | {spread} | {longest:.2f} s "
          f"| {idle:.0f}% | {'Misses ' + ', '.join(misses) if misses else 'Yes'} |")
    stuck = total("suspend_failed")
    if stuck:
        print(f"\nWarning: {stuck} suspends failed with {actors:g} actors.\n")
