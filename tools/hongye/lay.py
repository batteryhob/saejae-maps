"""Lay the granite bridge for A's a_l1, stone by stone. There is no sculpt behind it.

The deck drops 30 degrees onto a floor people walk across, so neither fitted span
in fit.py can be reused. This arch is lopsided: a round haunch against the ledge, a
crown over the riverside path, then a long shoulder that follows the deck down to a
low pier. Masonry stays out of the space a walker can reach, because only the map's
own slab and landing collide.

Work in map metres: s runs from the ledge to the river, y is height, v is across the
deck with + downstream. The GLB is sheared at the end to suit bridge.gd, which lays
+X along the slope and keeps Y plumb.
"""

import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "gwan"))
import common

# maps/a_data.gd a_l1, and the landing that src/geo/solids.gd _toe() adds to it.
LENGTH, TOP, DROP = 11.761374, 8.7, 6.85
GRADE = DROP / LENGTH
TIP, SIDE = 0.5, (0.72**2 - GRADE**2) ** 0.5  # fall per metre past the ends, and beside the low end
WING = 9.60  # front of the landing's wall. The slab's collision starts between s 9.46 and 9.62

# The opening. The path runs under s 5.5-6.1. A walker's head stops at the slab near s 8.1,
# or 8.45 out by the edge, so the shoulder keeps close to the slab until it is past them.
WEST, EAST, SPRING = 2.72, 9.40, 1.95
THIN, CREST = 0.48, 6.0  # least stone from deck to soffit, and where it is reached
RING, COPING = 0.50, 0.165
JOINT = 0.011
# Ground under the deck, measured in the map. Stones wholly inside it are not cut.
GROUND = np.array(
    [[-1, 8.55], [0, 8.45], [0.5, 7.2], [1, 5.72], [1.5, 4.15], [2, 3.2], [2.5, 2.4], [3, 1.72], [3.5, 1.6], [12, 1.66], [13, 1.3]]
)
rng = np.random.default_rng(15)
parts = []


def deck(s):
    return TOP - GRADE * np.asarray(s, float)


def walk(s, v=0.0):
    """Top of the map's own slab and its landings."""
    s, v = np.asarray(s, float), np.abs(np.asarray(v, float))
    y = np.where(s < 0, TOP + TIP * s, np.where(s > LENGTH, TOP - DROP - TIP * (s - LENGTH), deck(s)))
    return y - np.where(s < 0, TIP, SIDE) * np.maximum(v - 1.0, 0.0)


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)


def smooth(a, b, t):
    t = np.clip((t - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --- the arch line -----------------------------------------------------------


def arch_line():
    """Soffit from the ledge pier to the river pier, evenly spaced, with normals into the opening."""
    along = unit(np.array([1.0, -GRADE]))
    crest = np.array([CREST, deck(CREST) - THIN])
    r = (CREST - WEST) / (1 - along[1])
    hub = crest - r * np.array([-along[1], along[0]])
    a = np.linspace(np.pi, np.arctan2(*(crest - hub)[::-1]), 90)
    haunch = hub + r * np.c_[np.cos(a), np.sin(a)]
    foot = np.array([EAST, SPRING])
    corner = np.array([EAST, crest[1] - GRADE * (EAST - CREST)])
    p1, p2 = crest + 0.78 * (corner - crest), foot + 0.70 * (corner - foot)
    t = np.linspace(0, 1, 160)[1:, None]
    shoulder = (1 - t) ** 3 * crest + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t**2 * p2 + t**3 * foot
    line = np.vstack([haunch, shoulder])
    run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    even = np.linspace(0, run[-1], 400)
    line = np.c_[np.interp(even, run, line[:, 0]), np.interp(even, run, line[:, 1])]
    tangent = unit(np.gradient(line, axis=0))
    return even, line, np.c_[tangent[:, 1], -tangent[:, 0]]


RUN, LINE, INTO = arch_line()


def on_arch(t, lift=0.0):
    """Point at arc length t, lifted into the opening. A negative lift goes into the ring."""
    at = np.c_[np.interp(t, RUN, LINE[:, 0]), np.interp(t, RUN, LINE[:, 1])]
    into = unit(np.c_[np.interp(t, RUN, INTO[:, 0]), np.interp(t, RUN, INTO[:, 1])])
    return at + into * np.reshape(lift, (-1, 1))


# --- cutting a stone ---------------------------------------------------------


def clip(ring, normal, limit):
    """Keep the part of a convex outline where normal . p <= limit."""
    out = []
    for p, q in zip(ring, np.roll(ring, -1, axis=0)):
        a, b = p @ normal - limit, q @ normal - limit
        if a <= 0:
            out.append(p)
        if a * b < 0:
            out.append(p + (q - p) * a / (a - b))
    return np.array(out).reshape(-1, 2)


def area(ring):
    x, y = ring.T
    return 0.5 * np.sum(x * np.roll(y, -1) - y * np.roll(x, -1)) if len(ring) > 2 else 0.0


def edges(ring):
    """Outward normals of a counterclockwise outline, and how far out each edge lies."""
    along = np.roll(ring, -1, axis=0) - ring
    long = np.linalg.norm(along, axis=1) > 1e-6
    n = unit(np.c_[along[:, 1], -along[:, 0]])[long]
    return n, np.sum(n * ring[long], axis=1)


def inset(ring, gap):
    for n, limit in zip(*edges(ring)):
        ring = clip(ring, n, limit - gap)
        if len(ring) < 3:
            break
    return ring


def hew(ring):
    """Break the corners and let the long edges wander, as a chisel leaves them."""
    out = []
    for o, p, q in zip(np.roll(ring, 1, axis=0), ring, np.roll(ring, -1, axis=0)):
        back, on = np.linalg.norm(o - p), np.linalg.norm(q - p)
        if min(back, on) < 1e-4:
            continue
        cut = min(rng.uniform(0.018, 0.05), 0.3 * back, 0.3 * on)
        out += [p + (o - p) / back * cut, p + (q - p) / on * cut]
        steps = int(on / 0.26)
        for k in range(1, steps + 1):
            side = np.array([p[1] - q[1], q[0] - p[0]]) / on
            out.append(p + (q - p) * k / (steps + 1) + side * rng.uniform(0.0, 0.012))
    return np.array(out)


def stone(ring, put, proud=0.0, bevel=0.034, sunk=0.055, top=False, lean=None, rough=0.010, arris=0.60):
    """One block. ring is its outline on the face, put(a, b, lift) carries it into the map.

    top sends the dressed face to the paving, which bridge.gd paints like the path.
    lean(p) overrides the random tilt where feet need a known height.
    """
    ring = np.asarray(ring, float)
    if area(ring) < 0:
        ring = ring[::-1]
    ring = inset(ring, JOINT)
    if area(ring) < 0.010:
        return
    edge = hew(ring)
    mid = edge.mean(axis=0)
    span = np.ptp(edge, axis=0).min()
    n, limit = edges(ring)
    room = limit - n @ mid
    bevel, rough = min(bevel, 0.22 * span, 0.5 * room.min()), rough * min(1.0, span / 0.55)
    # Pull each point toward the middle until it is a bevel inside every edge. Sharp tips cannot fold.
    reach = np.maximum((edge - mid) @ n.T, 1e-9)
    inner = mid + (edge - mid) * np.minimum(((room - bevel) / reach).min(axis=1), 0.97)[:, None]
    core = mid + (inner - mid) * 0.52
    tilt = rng.uniform(-0.022, 0.022, 2)

    def level(p, noise):
        plane = (p - mid) @ tilt if lean is None else lean(p)
        return proud + plane + rng.normal(0, noise, len(p))

    rows = [
        (edge, np.full(len(edge), -sunk), 0.24),
        (edge, level(edge, 0.002) - 0.62 * bevel, arris),
        (inner, level(inner, 0.30 * rough), 0.93),
        (core, level(core, 0.5 * rough), 1.0),
        (mid[None], level(mid[None], 0.4 * rough), 1.0),
    ]
    points = np.vstack([put(p[:, 0], p[:, 1], h) for p, h, _ in rows])
    load = np.concatenate([np.full(len(p), c) for p, _, c in rows])
    n = len(edge)
    i, j = np.arange(n), (np.arange(n) + 1) % n
    faces, kind = [], []
    for k in range(3):
        a, b, c, d = i + k * n, j + k * n, j + (k + 1) * n, i + (k + 1) * n
        faces += [np.c_[a, b, c], np.c_[a, c, d]]
        kind += [np.full(2 * n, k)]
    faces.append(np.c_[i + 3 * n, j + 3 * n, np.full(n, 4 * n)])
    kind.append(np.full(n, 3))
    faces, kind = np.vstack(faces), np.concatenate(kind)
    out = (put(mid[:1], mid[1:], np.ones(1)) - put(mid[:1], mid[1:], np.zeros(1)))[0]
    face = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])[kind >= 2].sum(axis=0)
    if face @ out < 0:
        faces, face = faces[:, ::-1], -face
    # The dressed face reads as one plane of ink. Only its broken edge rolls away.
    flat = np.concatenate([np.full(len(p), w) for (p, _, _), w in zip(rows, (0.0, 0.0, 0.5, 0.8, 0.8))])
    parts.append((points, faces, load * rng.uniform(0.84, 1.0), top & (kind >= 1), rng.uniform(0, 1, 2), flat[:, None] * unit(face)))


def bed(points, wide, outward):
    """Dark mortar behind the joints. points is a grid of rows, wide points in each."""
    points = np.asarray(points, float)
    idx = np.arange(len(points)).reshape(-1, wide)
    a, b, c, d = idx[:-1, :-1].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel(), idx[:-1, 1:].ravel()
    faces = np.r_[np.c_[a, b, c], np.c_[a, c, d]]
    n = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    faces = faces[np.linalg.norm(n, axis=1) > 1e-9]
    if n.sum(axis=0) @ np.asarray(outward, float) < 0:
        faces = faces[:, ::-1]
    parts.append((points, faces, np.full(len(points), 0.26), np.zeros(len(faces), bool), np.zeros(2), np.zeros_like(points)))


def cuts(a, b, size, spread=0.22):
    """Joints from a to b, near size apart and never regular."""
    n = max(1, round((b - a) / size))
    at = np.linspace(a, b, n + 1)
    at[1:-1] += rng.uniform(-spread, spread, n - 1) * (b - a) / n
    return at


def box(a, b, c, d):
    return np.array([[a, c], [b, c], [b, d], [a, d]], float)


# --- faces -------------------------------------------------------------------

# Both springings sit on a bed joint, so each pier ends in a level course.
COURSES = np.array([1.0, 1.42, SPRING, 2.38, LINE[0, 1], 3.34, 3.92, 4.38, 4.95, 5.42, 5.98, 6.45, 7.02, 7.52, 8.05, 8.6])
VOUSSOIRS = cuts(0.0, RUN[-1], 0.56, 0.07)


def buried(ring):
    return np.all(ring[:, 1] < np.interp(ring[:, 0], *GROUND.T) - 0.28)


def outside_ring(ring):
    """Cut a course stone back to the ring, and tuck its edge behind the proud ring stones.

    The ring bulges outward, so every tangent clears it. Take the one that spares the most stone.
    """
    return max((clip(ring, n, p @ n + 0.10) for n, p in zip(INTO[::8], on_arch(RUN[::8], -RING))), key=area)


def ashlar(a, b, low, high, size):
    """One course of uneven blocks from a to b. Upright joints lean and a few blocks are two high."""
    at = cuts(a, b, size)
    foot, head = at.copy(), at.copy()
    foot[1:-1] += rng.uniform(-0.055, 0.055, len(at) - 2)
    head[1:-1] += rng.uniform(-0.055, 0.055, len(at) - 2)
    wave = lambda y, s: y + 0.016 * np.sin(2.1 * s + 7.3 * y) + 0.010 * np.sin(5.3 * s + 3.1 * y)
    for k in range(len(at) - 1):
        ring = np.array([[foot[k], wave(low, foot[k])], [foot[k + 1], wave(low, foot[k + 1])], [head[k + 1], wave(high, head[k + 1])], [head[k], wave(high, head[k])]])
        if high - low > 0.54 and rng.random() < 0.2:
            split = np.array([rng.uniform(-0.05, 0.05), 1.0])
            level = ring.mean(axis=0) @ split + rng.uniform(-0.06, 0.06)
            yield clip(ring, split, level)
            yield clip(ring, -split, -level)
        else:
            yield ring


def lay_side(sign):
    def put(a, b, lift):
        return np.c_[a, b, sign * (1.0 + lift)]

    slope = np.array([GRADE, 1.0])
    outer = on_arch(RUN, -RING)
    crown = np.argmax(outer[:, 1])
    for low, high in zip(COURSES[:-1], COURSES[1:]):
        runs = [(-0.34, WING + 0.2)]
        if low < outer[crown, 1]:
            # The course stops at the pier, or at the ring once it has risen past the springing.
            west = WEST if high <= LINE[0, 1] else np.interp(high, outer[:crown, 1], outer[:crown, 0])
            east = EAST if high <= SPRING else np.interp(-high, -outer[crown:, 1], outer[crown:, 0])
            runs = [(-0.34, west), (east, WING + 0.2)]
        for a, b in runs:
            if b - a < 0.05:
                continue
            for ring in ashlar(a, b, low, high, rng.uniform(0.78, 1.05)):
                ring = clip(clip(ring, slope, TOP - COPING), np.array([-TIP, 1.0]), TOP - COPING)
                if len(ring) < 3 or buried(ring):
                    continue
                if (high > LINE[0, 1]) if a < 0 else (high > SPRING):
                    ring = outside_ring(ring)
                if len(ring) > 2:
                    stone(ring, put, proud=rng.uniform(-0.014, 0.012))
    # Ring stones run through to the soffit, a little proud of the courses.
    for a, b in zip(VOUSSOIRS[:-1], VOUSSOIRS[1:]):
        t = np.linspace(a, b, 3)
        # Where the wall above would thin to a sliver, the whole stone fills it up to the coping.
        room = TOP - COPING - (on_arch(t, -RING) @ slope)[1]
        ring = np.vstack([on_arch(t, 0.0), on_arch(t, -RING - (0.4 if room < 0.26 else 0.0))[::-1]])
        ring = clip(ring if area(ring) > 0 else ring[::-1], slope, TOP - COPING + 0.02)
        stone(ring, put, proud=0.028 + rng.uniform(-0.006, 0.008), bevel=0.028)
    # Mortar: above the arch, then the solid ends.
    cut = on_arch(RUN, -0.04)
    grid = [[(s, y, sign * 0.955), (s, deck(s) - 0.10, sign * 0.955)] for s, y in cut]
    ends = []
    for s in np.linspace(-0.3, cut[0, 0], 9):
        ends.append([(s, np.interp(s, *GROUND.T) - 0.5, sign * 0.955), (s, min(walk(s), deck(s)) - 0.10, sign * 0.955)])
    bed(np.array(ends + grid).reshape(-1, 3), 2, (0, 0, sign))
    tail = [[(s, 1.1, sign * 0.955), (s, deck(s) - 0.10, sign * 0.955)] for s in np.linspace(cut[-1, 0], WING + 0.2, 4)]
    bed(np.array(tail).reshape(-1, 3), 2, (0, 0, sign))


def lay_soffit():
    def put(a, b, lift):
        p = on_arch(a, lift)
        return np.c_[p, b]

    for k, (a, b) in enumerate(zip(VOUSSOIRS[:-1], VOUSSOIRS[1:])):
        joints = [-1.0, *(np.array([-0.34, 0.36]) + (0.17 if k % 2 else -0.15) + rng.uniform(-0.06, 0.06, 2)), 1.0]
        for c, d in zip(joints[:-1], joints[1:]):
            stone(box(a, b, c, d), put, proud=rng.uniform(-0.010, 0.0), bevel=0.020, arris=0.46)
    under = on_arch(RUN[::8], -0.04)
    bed(np.array([[(s, y, -0.96), (s, y, 0.96)] for s, y in under]).reshape(-1, 3), 2, (0, -1, 0))


def lay_pier(s, facing, top):
    """The upright face below a springing."""

    def put(a, b, lift):
        return np.c_[s + facing * lift, b, a]

    for k, (low, high) in enumerate(zip(COURSES[:-1], COURSES[1:])):
        ring = clip(box(-1, 1, low, high), np.array([0, 1.0]), top)
        if len(ring) < 3:
            break
        joint = rng.uniform(-0.45, -0.1) if k % 2 else rng.uniform(0.1, 0.45)
        for part in (clip(ring, np.array([1.0, 0]), joint), clip(ring, np.array([-1.0, 0]), -joint)):
            stone(part, put, proud=rng.uniform(-0.010, 0.006))
    back = s - facing * 0.045
    bed([(back, 1.0, -0.96), (back, 1.0, 0.96), (back, top + 0.03, -0.96), (back, top + 0.03, 0.96)], 2, (facing, 0, 0))


# --- what the feet touch -----------------------------------------------------


def on_walk(a, b, lift):
    return np.c_[a, walk(a, b) + lift / 0.85, b]


def lay_deck():
    """Slabs that lie a little flatter than the slope, so each one ends in a low toe hold."""
    rows = np.linspace(0, LENGTH, 25)
    rows[1:-1] += rng.uniform(-0.035, 0.035, 23)
    for k, (a, b) in enumerate(zip(rows[:-1], rows[1:])):
        joints = [-0.82, *cuts(-0.82, 0.82, 0.62 if k % 2 else 0.86, 0.2)[1:-1], 0.82]

        def lean(p, a=a, b=b):
            return -0.020 + 0.040 * (p[:, 0] - a) / (b - a)

        for c, d in zip(joints[:-1], joints[1:]):
            stone(box(a, b, c, d), on_walk, bevel=0.020, top=True, lean=lean, rough=0.005)
    # A splayed sill on the ledge and one worn step at the river end, over the map's own landings.
    flush = lambda p: np.zeros(len(p))
    for near, far, wide in ((0.0, -0.42, 1.36), (LENGTH, LENGTH + 0.66, 1.0)):
        split = rng.uniform(-0.25, 0.25)
        for hand in (-1, 1):
            ring = [[near, split], [near, 1.02 * hand], [far, wide * hand], [far, split]]
            stone(ring, on_walk, bevel=0.024, top=True, lean=flush, rough=0.005)
    s = np.r_[-0.38, 0.0, LENGTH, LENGTH + 0.6]
    bed(np.array([[(q, walk(q) - 0.052, -1.0), (q, walk(q) - 0.052, 1.0)] for q in s]).reshape(-1, 3), 2, (0, 1, 0))


def lay_coping(sign):
    """Edge stones square to the slope. They overhang the walls and stay flush with the slabs."""
    along, up = unit(np.array([1.0, -GRADE])), unit(np.array([GRADE, 1.0]))
    profile = np.array(
        [[0.815, -0.06], [0.815, 0.012], [0.840, 0.028], [0.96, 0.031], [1.085, 0.026], [1.118, 0.0], [1.126, -0.07], [1.110, -0.125], [1.075, -0.143], [0.97, -0.143]]
    )
    load = np.array([0.36, 0.74, 0.95, 1.0, 0.97, 0.86, 0.97, 0.84, 0.66, 0.42])
    joints = cuts(-0.02, LENGTH / along[0] + 0.02, 1.12, 0.16)
    for a, b in zip(joints[:-1], joints[1:]):
        at = np.r_[a + 0.010, a + 0.034, np.linspace(a, b, max(2, int((b - a) / 0.3)) + 1)[1:-1], b - 0.034, b - 0.010]
        drop, swing = rng.uniform(-0.007, 0.006), rng.uniform(-0.012, 0.012)
        points, loads = [], []
        for k, q in enumerate(at):
            end = k in (0, len(at) - 1)
            shape = np.array([0.965, -0.055]) + (profile - [0.965, -0.055]) * (0.90 if end else 1.0)
            shape = shape + rng.normal(0, 0.0028, shape.shape) + [swing * (q - a), drop]
            sy = np.array([0, TOP]) + along * q + shape[:, 1:] * up
            points.append(np.c_[sy, sign * shape[:, 0]])
            loads.append(load * (0.62 if end else 1.0))
        points, wide = np.vstack(points), len(profile)
        idx = np.arange(len(points)).reshape(-1, wide)
        p, q, r, t = idx[:-1, :-1].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel(), idx[:-1, 1:].ravel()
        faces = np.r_[np.c_[p, q, r], np.c_[p, r, t]]
        column = np.tile(np.tile(np.arange(wide - 1), len(at) - 1), 2)
        for cap, flip in ((idx[0], False), (idx[-1], True)):
            fan = np.c_[np.full(wide - 2, cap[0]), cap[1:-1], cap[2:]]
            faces = np.r_[faces, fan[:, ::-1] if flip else fan]
            column = np.r_[column, np.full(wide - 2, 99)]
        if sign < 0:
            faces = faces[:, ::-1]
        middle = faces[(column == 3)][0]
        n = np.cross(points[middle[1]] - points[middle[0]], points[middle[2]] - points[middle[0]])
        if n[1] < 0:
            faces = faces[:, ::-1]
        tone = rng.uniform(0.90, 1.0)
        parts.append((points, faces, np.concatenate(loads) * tone, (column >= 1) & (column <= 3), rng.uniform(0, 1, 2), np.zeros_like(points)))


def cell(at, seeds, ring):
    """The part of ring that lies nearer to at than to any other seed."""
    for other in seeds:
        n = other - at
        if n.any() and len(ring) > 2:
            ring = clip(ring, n, (other + at) @ n * 0.5)
    return ring


def lay_wing(sign):
    """The landing's own slope, paved with field stones, and the low wall that holds it."""
    line = np.array([[WING - 0.05, 1.0], [WING - 0.05, 4.84], [LENGTH + 0.06, 1.86], [LENGTH + 0.62, 1.0]])
    seeds = []
    for i, s in enumerate(np.arange(WING + 0.14, LENGTH + 0.9, 0.58)):
        for v in np.arange(1.2, 5.0, 0.74):
            seeds.append([s, v + 0.37 * (i % 2)] + rng.uniform(-0.19, 0.19, 2))
    seeds, slim = np.array(seeds), [True]
    while any(slim):  # a sliver gives its ground to the stones around it
        rings = [cell(at, seeds, line if area(line) > 0 else line[::-1]) for at in seeds]
        slim = [len(ring) < 3 or 2 * area(ring) / np.linalg.norm(np.roll(ring, -1, axis=0) - ring, axis=1).sum() < 0.10 for ring in rings]
        seeds = seeds[~np.array(slim)]
    for ring in rings:
        lip = ring[:, 0].min() < WING
        stone(ring, lambda a, b, h: on_walk(a, sign * b, h), proud=rng.uniform(-0.010, 0.012), bevel=0.030, sunk=0.15 if lip else 0.06, top=True, lean=lambda p: np.zeros(len(p)), rough=0.012)
    grid = []
    for s in np.linspace(WING - 0.02, LENGTH + 0.6, 6):
        out = np.interp(s, line[1:, 0], line[1:, 1])
        grid.append([(s, walk(s, v) - 0.055, sign * v) for v in np.linspace(0.97, max(out, 1.02), 5)])
    bed(np.array(grid).reshape(-1, 3), 5, (0, 1, 0))

    def put(a, b, lift):
        return np.c_[WING - lift, b, sign * a]

    top = np.array([SIDE, 1.0])
    crown = float(deck(WING)) + SIDE - 0.12
    for low, high in zip(COURSES[:-1], COURSES[1:]):
        for ring in ashlar(1.0, 5.0, low, high, rng.uniform(0.7, 0.95)):
            ring = clip(ring, top, crown)
            if len(ring) > 2 and ring[:, 1].max() > 1.45:
                stone(ring, put, proud=rng.uniform(-0.012, 0.010))
    v = np.linspace(0.95, 5.0, 6)
    bed(np.array([[(WING + 0.045, 1.0, sign * q), (WING + 0.045, crown - SIDE * q + 0.03, sign * q)] for q in v]).reshape(-1, 3), 2, (-1, 0, 0))


# --- paint and write ---------------------------------------------------------


def write(output):
    common.groups.clear()
    shear = np.array([[1, -GRADE, 0], [0, 1, 0], [0, 0, 1.0]])
    total = 0
    for points, faces, load, top, shift, plane in parts:
        cross = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
        normal = np.zeros_like(points)
        for i in range(3):
            np.add.at(normal, faces[:, i], cross)
        normal = unit(unit(normal) * (1 - np.linalg.norm(plane, axis=1, keepdims=True)) + plane)
        normal[np.linalg.norm(normal, axis=1) < 0.9] = [0, 1, 0]
        s, y, v = points.T
        below = deck(s) - y
        c = load - 0.14 * smooth(0.4, 4.0, below) - 0.15 * smooth(0.1, 0.8, -normal[:, 1])
        c -= 0.06 * (1 - smooth(0.5, 1.64, np.abs(v))) * smooth(0.0, 1.0, below)
        c -= 0.10 * (1 - smooth(0.0, 0.45, y - np.interp(s, *GROUND.T)))
        c = np.clip(c, 0.20, 1.0)
        uv = np.c_[s - LENGTH / 2 + 0.5 * v, y - 5.3 + 0.91 * v] / [3.4, 4.5] + shift
        model = np.c_[s - LENGTH / 2, y - deck(s), v]
        for name, mask in (("Arch", ~top), ("Deck", top)):
            if not mask.any():
                continue
            used, ids = np.unique(faces[mask], return_inverse=True)
            common.push(name, "Granite", model[used], uv[used], np.c_[c, c, c][used], ids.reshape(-1, 3), (normal @ shear.T)[used])
        total += len(faces)
    common.write(output / "a.glb", True, scene="Hongye", generator="Saejae / laid ramp arch", palette=["Granite"])


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    for hand in (-1, 1):
        lay_side(hand)
        lay_coping(hand)
        lay_wing(hand)
    lay_soffit()
    lay_pier(WEST, 1, LINE[0, 1])
    lay_pier(EAST, -1, SPRING)
    lay_deck()
    args.output.mkdir(parents=True, exist_ok=True)
    write(args.output)
