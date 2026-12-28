"""Protect the player–camera line while walking and rotating at each entrance.

The corridor is a horizontal trunk proxy in world metres. It guards planted
trees, not leaves, fixed game geometry or overhead ledges. Freeze these paths
from the clean game, then check both replays against them in entries.py.
"""
import json
import math
from pathlib import Path

REFERENCE = Path(__file__).with_name("entry_sweeps.json")
TICKS = list(range(89, 270, 4))
RADIUS = .62  # central character clearance, matching the body_line mask at half coverage


def samples(log):
    rows = [json.loads(row[6:]) for row in log.splitlines() if row.startswith("SWEEP ")]
    if [r[0] for r in rows] != TICKS or any(len(r) != 5 for r in rows):
        raise ValueError("Incomplete entrance camera sweep")
    return [r[1:] for r in rows]


def reference(name):
    points = json.loads(REFERENCE.read_text())[name]
    if len(points) != len(TICKS) or any(len(r) != 4 or not all(map(math.isfinite, r)) for r in points):
        raise ValueError(f"{name}: invalid entrance camera reference")
    return points


def verify(name, log):
    actual = samples(log)
    for tick, row, ref in zip(TICKS, actual, reference(name)):
        if any(not abs(a-b) <= .0001 for a, b in zip(row, ref)):
            raise ValueError(f"{name}: entrance camera sweep changed at {tick}")
    return actual


def corridor(name):
    """Cover the linear path between observations at steps of at most 5 cm."""
    points = reference(name)
    lines = [points[0]]
    for a, b in zip(points, points[1:]):
        step = max(math.dist(a[:2], b[:2]), math.dist(a[2:], b[2:]))
        steps = math.ceil(step / .05)
        for i in range(1, steps+1):
            lines.append([x + (y-x)*i/steps for x, y in zip(a, b)])
    return lines


def blocks(x, z, path):
    for ax, az, bx, bz in path:
        if not (min(ax, bx)-RADIUS <= x <= max(ax, bx)+RADIUS and
                min(az, bz)-RADIUS <= z <= max(az, bz)+RADIUS):
            continue
        u, v = bx-ax, bz-az
        t = ((x-ax)*u + (z-az)*v) / max(u*u + v*v, 1.e-12)
        t = min(1., max(0., t))
        if (x-ax-u*t)**2 + (z-az-v*t)**2 <= RADIUS**2:
            return True
    return False
