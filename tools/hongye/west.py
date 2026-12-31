"""Fit a single granite arch to the two shoulders of Garangipgol's west crossing.

Local X follows k_l1. The game places the grade and keeps the masonry plumb.
The haunches take their relief and paint from the survey of F in lay.py.
"""
import argparse
from pathlib import Path

import numpy as np

from lay import HONGYE, Wall, common, quarry

HALF = np.hypot(57, 3) / 2
GRADE = 0.6 / (2 * HALF)
# The west wall falls faster. Put the crown above the gully, not the midpoint of the deck.
CENTER, RADIUS, CROWN = -2.2, 22.6, 2.35
SPRING = -(RADIUS + CROWN)
RING = 1.38
# Highest required burial depth at the two edges of the bridge, with a margin.
BANKS = np.array([[-30, 2], [-27, 2.3], [-25, 7.4], [-22, 15.6], [-19, 23.2],
                  [15, 21.6], [18, 16.7], [21, 11.2], [25, 3.9], [27, 2], [30, 2]])


def paint(node, vertices, faces, value):
    """Use hard normals at chisel cuts and the same UV projection as the coping."""
    p = np.asarray(vertices, float)
    tri = p[np.asarray(faces)]
    a, b, c = tri.transpose(1, 0, 2)
    normals = common.unit(np.cross(b - a, c - a))
    corners = tri.reshape(-1, 3)
    x, y, z = corners.T
    uv = np.c_[x + 0.50 * z, y + 0.91 * z] / [3.4, 4.5]
    load = np.broadcast_to(value, (len(p),))[faces].reshape(-1)
    load = load - 0.12 * np.clip((-y - 0.4) / 4, 0, 1) - 0.12 * np.repeat(np.maximum(-normals[:, 1], 0), 3)
    common.push(node, "Granite", corners, uv, np.repeat(load[:, None], 3, 1),
                np.arange(len(corners)).reshape(-1, 3), np.repeat(normals, 3, 0))


def bed():
    """Closed backing behind all joints, including the two approach slopes."""
    x = np.unique(np.r_[np.linspace(-HALF, HALF, 241), -HALF-2.5, HALF+2.5])
    top = -0.024 - np.maximum(0, abs(x) - HALF) * (0.50 + np.sign(x) * GRADE)
    soffit = SPRING + np.sqrt(np.maximum(0, RADIUS**2 - (x-CENTER)**2)) + 0.11
    base = np.maximum(soffit, -np.interp(x, *BANKS.T))
    points = []
    top_faces, sides = [], []
    for u, hi, lo in zip(x, top, base):
        i = len(points)
        points.extend([(u, hi, 1.6), (u, hi, -1.6), (u, lo, -1.6), (u, lo, 1.6)])
        if not i:
            sides.extend([[0, 1, 2], [0, 2, 3]])
            continue
        for j in range(4):
            a, b = i - 4 + j, i - 4 + (j + 1) % 4
            (top_faces if j == 0 else sides).extend([[a, a+4, b+4], [a, b+4, b]])
    sides.extend([[i, i+2, i+1], [i, i+3, i+2]])
    paint("Deck", points, top_faces, .84)
    paint("Arch", points, sides, .65)


def stone(outline, half, value, bevel):
    """One through-stone. A narrow bevel catches light without a drawn joint."""
    outline = np.asarray(outline)
    mid = outline.mean(axis=0)
    lengths = np.linalg.norm(np.roll(outline, -1, axis=0) - outline, axis=1)
    inset = min(bevel, lengths.min() * .18)
    inner = outline + common.unit(mid-outline) * inset * 1.65
    n = len(outline)
    faces = []
    for j in range(1, n - 1):
        faces.extend([[0, j+1, j], [3*n, 3*n+j, 3*n+j+1]])
    for k in range(3):
        for j in range(n):
            a, b = k*n+j, k*n+(j+1)%n
            faces.extend([[a, b, b+n], [a, b+n, a+n]])
    xy = np.vstack([inner, outline, outline, inner])
    z = np.repeat([-half, -half+inset, half-inset, half], n)
    shade = np.repeat([value, value-.18, value-.18, value], n)
    paint("Arch", np.c_[xy, z], faces, shade)


def vault(rng):
    # Radial joints, with a single key over the centre. The voussoirs
    # run across the entire soffit so that there is no seam along its axis.
    cuts = np.linspace(-1.22, 1.22, 46)
    cuts[1:-1] += rng.uniform(-.003, .003, len(cuts)-2)
    for i, (a, b) in enumerate(zip(cuts, cuts[1:])):
        key = i == len(cuts)//2-1
        face = RADIUS - rng.uniform(.0, .023) - .055 * key
        back = RADIUS + RING + .08 * key
        angle = np.array([a+.00015, b-.00015, b-.00015, a+.00015])
        radius = np.array([face, face, back, back])
        outline = np.c_[CENTER + radius*np.sin(angle), SPRING + radius*np.cos(angle)]
        stone(outline, rng.uniform(1.742, 1.774) + .043*key, rng.uniform(.91, .997), .047)


def shoulders(rng):
    # Cut the beds to the outside of the ring. Alternate the joints and
    # bury the last stones in the surveyed bank at each elevation.
    outer = RADIUS + RING - .028
    high = -.27
    while high > -17:
        low = high - rng.uniform(.58, .85)
        for side in (-1, 1):
            reach = HALF - side * CENTER
            start, foot = np.sqrt(np.maximum(0, outer**2 - (np.array([high, low]) - SPRING)**2))
            if foot > reach:
                continue
            count = max(1, round((reach-foot) / rng.uniform(1.35, 1.85)))
            cuts = np.linspace(foot, reach, count+1)
            cuts[1:-1] += rng.uniform(-.34, .34, count-1)
            for i, (left, right) in enumerate(zip(cuts, cuts[1:])):
                x = CENTER + side*left
                if -high > np.interp(x, *BANKS.T) + .14:
                    break
                if right-left < .15:
                    continue
                # The course above the crown is rectangular at the centre.
                # A cut from its top corner to the arc would expose a wedge
                # of the uncarved backing just above the keystone.
                if not i and high > SPRING + outer:
                    left = 0.0
                a = start if not i else left
                poly = np.array([[left+.007, low+.006], [right-.007, low+.006],
                                 [right-.007, high-.006], [a+.007, high-.006]])
                poly[:, 0] = CENTER + side*poly[:, 0]
                yield poly[::side], (x, high)
        high = low


def build(dest):
    rng = np.random.default_rng(411)
    common.groups.clear()
    points, normals, values, _ = quarry(HONGYE / "f.glb")
    wall = Wall(points, normals, values)
    bed()
    vault(rng)
    blocks, samples = zip(*shoulders(rng))
    x, y = np.array(samples).T
    relief, wash = wall((x - CENTER) * .32, y * .42 - .6)
    for polygon, height, pigment in zip(blocks, relief, wash):
        width = 1.667 + np.clip(height, -.032, .032) + rng.uniform(-.008, .008)
        value = .50 + .45 * pigment + rng.uniform(-.036, .036)
        stone(polygon, width, value, rng.uniform(.023, .043))
    common.write(dest, True, scene="Hongye", generator="Saejae / Garangipgol west vault", palette=["Granite"])


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    build(cli.parse_args().output)
