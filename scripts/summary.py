#!/usr/bin/env python3
"""Add up all runs of the same setup in results/capacity.csv."""
import csv
from collections import defaultdict

groups = defaultdict(list)
with open("results/capacity.csv") as f:
    for r in csv.DictReader(f):
        groups[tuple(float(r[k]) for k in ("workers", "rest_s", "awake_s", "actors"))].append(r)

print("| Actors | Workers | Rest / awake | Runs | Requests | Success | Wakes under 1 s "
      "| p95 per run | Longest | Idle CPU | Meets SLOs? |")
print("|" + "---|" * 11)
for (workers, rest, awake, actors), runs in sorted(groups.items()):
    total = lambda k: sum(int(r[k]) for r in runs)
    req, ok, fast = total("requests"), total("ok"), total("under_1s")
    success = ok / req if req else 0
    quick = fast / ok if ok else 0
    misses = [n for n, bad in (("SLO 1", success < 0.99), ("SLO 2", quick < 0.95)) if bad]
    p95 = sorted(int(r["p95_ms"]) / 1000 for r in runs)
    spread = f"{p95[0]:.2f}-{p95[-1]:.2f} s" if len(p95) > 1 else f"{p95[0]:.2f} s"
    longest = max(int(r["max_ms"]) for r in runs) / 1000
    idle = min(float(r["idle_cpu_pct"]) for r in runs)
    print(f"| {actors:g} | {workers:g} | {rest:g} s / {awake:g} s | {len(runs)} | {req} "
          f"| {100 * success:.2f}% | {100 * quick:.2f}% | {spread} | {longest:.2f} s "
          f"| {idle:.0f}% | {'Misses ' + ', '.join(misses) if misses else 'Yes'} |")
    stuck = total("suspend_failed")
    if stuck:
        print(f"\nWarning: {stuck} suspends failed with {actors:g} actors.\n")
