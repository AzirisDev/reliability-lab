#!/usr/bin/env python3
"""Draw docs/images/capacity.svg from results/capacity.csv (no extra packages)."""
import csv
import math
from collections import defaultdict

SLO1, SLO2 = 99, 95
BLUE, ORANGE, INK, GRAY, GRID, BASE = "#257de0", "#f47230", "#191919", "#666666", "#e7e7e7", "#c2c2c2"

sums = defaultdict(lambda: [0, 0, 0])
with open("results/capacity.csv") as f:
    for r in csv.DictReader(f):
        if (r["workers"], float(r["rest_s"]), float(r["awake_s"])) != ("2", 10, 1):
            continue
        for i, k in enumerate(("requests", "ok", "under_1s")):
            sums[int(r["actors"])][i] += int(r[k])
points = [(n, 100 * ok / req, 100 * fast / ok) for n, (req, ok, fast) in sorted(sums.items())]

# Largest size that meets both targets, with every smaller size meeting them too.
limit = None
for n, success, fast in points:
    if success < SLO1 or fast < SLO2:
        break
    limit = n

W, H, L, R, T, B = 800, 460, 56, 150, 96, 56
low = math.floor(min(min(p[1:]) for p in points) / 10) * 10
last = points[-1][0]
x = lambda n: L + (W - L - R) * n / last
y = lambda v: T + (H - T - B) * (100 - v) / (100 - low)
out = []
add = out.append


def text(px, py, s, color=GRAY, size=12, anchor="start", weight=400):
    add(f'<text x="{px:.1f}" y="{py:.1f}" fill="{color}" font-size="{size}" '
        f'text-anchor="{anchor}" font-weight="{weight}">{s}</text>')


add(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" '
    'font-family="system-ui, -apple-system, Segoe UI, Helvetica, Arial, sans-serif" role="img" '
    'aria-label="Success rate and share of wakes under 1 second, by number of agents">')
add(f'<rect width="{W}" height="{H}" fill="#ffffff"/>')
text(L, 28, "Wakes become slow before requests fail", INK, 18, weight=600)
text(L, 48, "Agents sharing 2 workers. Each is awake for 1 s, then rests for about 10 s.", size=13)
for px, color, name in ((L, BLUE, "Requests that succeeded"),
                        (L + 200, ORANGE, "Successful wakes under 1 second")):
    add(f'<circle cx="{px + 5}" cy="70" r="5" fill="{color}"/>')
    text(px + 16, 74, name, INK)

if limit:
    add(f'<rect x="{x(0):.1f}" y="{T}" width="{x(limit) - x(0):.1f}" height="{H - T - B}" fill="#f3f3f3"/>')
    text(x(0) + 8, H - B - 26, "Meets both", INK, weight=600)
    text(x(0) + 8, H - B - 10, f"up to {limit} agents", INK)
for v in range(low, 101, 10):
    add(f'<line x1="{L}" x2="{W - R}" y1="{y(v):.1f}" y2="{y(v):.1f}" stroke="{BASE if v == low else GRID}"/>')
    text(L - 8, y(v) + 4, f"{v}%", anchor="end")
for v, name in ((SLO1, "SLO 1 target"), (SLO2, "SLO 2 target")):
    add(f'<line x1="{L}" x2="{W - R}" y1="{y(v):.1f}" y2="{y(v):.1f}" stroke="{GRAY}" '
        'stroke-width="1.5" stroke-dasharray="6 4"/>')
    text(W - R + 8, y(v) + 4, f"{name} {v}%")
for n in range(0, last + 1, 4):
    text(x(n), H - B + 18, n, anchor="middle")
text((L + W - R) / 2, H - 12, "Number of agents", anchor="middle")

for i, color in ((1, BLUE), (2, ORANGE)):
    path = " ".join(f"{x(p[0]):.1f},{y(p[i]):.1f}" for p in points)
    add(f'<polyline points="{path}" fill="none" stroke="{color}" stroke-width="2" '
        'stroke-linejoin="round" stroke-linecap="round"/>')
    for p in points:
        add(f'<circle cx="{x(p[0]):.1f}" cy="{y(p[i]):.1f}" r="4.5" fill="{color}" '
            'stroke="#ffffff" stroke-width="2"/>')
    text(W - R + 8, y(points[-1][i]) + 4, f"{points[-1][i]:.1f}%", INK, weight=600)
add("</svg>")

with open("docs/images/capacity.svg", "w") as f:
    f.write("\n".join(out) + "\n")
print(f"docs/images/capacity.svg written, largest size meeting both SLOs: {limit}")
