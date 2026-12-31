"""Fit the unpainted Higgsfield bridge to K's east crossing. Local X runs along the deck."""
from pathlib import Path
from tempfile import TemporaryDirectory
import argparse
import math
import random

import numpy as np
from scipy.signal import find_peaks
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from fit import _glb, clean_shell, common as c, fs, read_sculpt, relief

SOURCE = "dff034a4301d9662cb5eb84f52fa8a9dbdd5adfee6cecc8ee33c05aab77f201c"
LENGTH = math.hypot(67, 6)
HALF = LENGTH * 0.5
ANCHOR = HALF - 0.84
SIDES = (-1, 1)
CABLE = 1.77
RAISE = 1.48
CROWN = 2.62 + RAISE
X = c.X


def post(v, f):
    """Keep the upright with the intact crown. The two far posts in the scan are smaller."""
    x, y, z = v.T
    keep = (x > 0.395) & (x < 0.452) & (z > 0.074) & (y > -0.045)
    f = f[keep[f].all(axis=1)]
    conn = coo_matrix((np.ones(f.size), (f.ravel(), np.roll(f, 1, axis=1).ravel())),
                      shape=(len(v), len(v)))
    _, labels = connected_components(conn, directed=False)
    f = f[labels[f[:, 0]] == np.argmax(np.bincount(labels))]
    take, remap = np.unique(f, return_inverse=True)
    # Trim the plank and old cable sockets underneath new mortise and rope wrappings.
    p = (v[take] - [0.423, -0.059, 0.106]) * 16.8
    p, t = fs.simplify(p, remap.reshape(-1, 3), target_count=6500)
    # Remove loose vertices and collapsed cut triangles before welding the ink outline.
    a, b, d = p[t].transpose(1, 0, 2)
    t = t[np.linalg.norm(np.cross(b - a, d - a), axis=1) > 1e-8]
    t = clean_shell(t)
    rims = t[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
    _, first, incidence = np.unique(np.sort(rims, axis=1), axis=0, return_index=True, return_counts=True)
    assert incidence.max() == 2
    border = rims[first[incidence == 1]]
    # Close the shaft underneath the foot binding and the old socket under the hawser.
    successors = dict(border)
    assert len(successors) == len(border) and set(successors) == set(successors.values())
    caps = []
    while successors:
        start = next(iter(successors))
        ring = [start]
        while (nxt := successors.pop(ring[-1])) != start:
            ring.append(nxt)
        if p[ring, 1].max() < .5:
            p[ring, 1] = .21
        center = len(p)
        p = np.vstack((p, p[ring].mean(axis=0)))
        caps.extend([b, a, center] for a, b in zip(ring, ring[1:] + ring[:1]))
    t = np.vstack((t, caps))
    keep, inverse = np.unique(t, return_inverse=True)
    p, t = p[keep], inverse.reshape(-1, 3)
    # Remove the old rope stub where it met the shaft. Extend only the plain
    # portion below the shoulder, preserving the proportions of the crown.
    radius = np.hypot(p[:, 0], p[:, 2])
    collar = (p[:, 1] > 2.32) & (p[:, 1] < 2.81) & (radius > .416)
    p[collar, 0] *= .416 / radius[collar]
    p[collar, 2] *= .416 / radius[collar]
    p[:, 1] += RAISE * np.clip((p[:, 1] - 1.23) / 1.03, 0, 1)
    n, occlusion = relief(p, t)
    u, h, w = p.T
    mask = (h > 3.07 + RAISE) & (h < 3.47 + RAISE)
    shade = (.80 - .32 * mask - .24 * (h < .58)) * (1 - occlusion)
    uv = np.column_stack(((u + w) * .54, h * .31))
    for end in SIDES:
        for side in SIDES:
            sign = np.array([end, 1, side])
            at = np.array([end * ANCHOR, 0, side * 2.035])
            tris = t if end == side else t[:, ::-1]
            c.push("Posts", "Pine", p * sign + at, uv, shade[:, None] * np.ones(3), tris, n * sign)
            c.stone("Piers", at[0], at[2], -.91, 1.20, 1.16, 1.00)
            c.stone("Piers", at[0], at[2], .09, 1.05, 1.03, .17)
            # Round rope turns about the hewn post. The lower collar encloses the cut.
            for y, rad, turns in [(.37, .49, 3), (1.07, .48, 3), (CROWN, .442, 4)]:
                angle = np.linspace(0, turns * math.tau, turns * 18 + 1)
                coil = np.column_stack((rad * np.cos(angle), y + np.linspace(-.11, .11, len(angle)),
                                        rad * np.sin(angle)))
                c.tube("Bindings", "Maru", coil + at, .052, .84, 6)
            # Tie back on the bank, well outside the walking width.
            foot = np.array([end * (HALF + 1.56), -.46, side * 2.12])
            c.stone("Piers", foot[0], foot[2], -1.32, .82, .86, 1.11)
            c.tube("Ropes", "Maru", [at + c.Y * CROWN, foot], .108, .59, 9)


def boards(v):
    """Read the board spacing and dressed edge from the centre of the sculpt.
    Regularise walking heights, retaining individual board widths and rounded ends.
    """
    x, y, z = v.T
    mask = (abs(x) < .157) & (abs(z) < .032) & (y < -.055) & (y > -.083)
    # Pairs of close vertical end grain surfaces form the valleys between planks.
    weight, edge = np.histogram(x[mask], bins=160, range=(-.16, .16))
    steps = edge[find_peaks(weight, distance=9, prominence=24)[0]]
    widths = np.diff(steps)
    widths = widths[(widths > .016) & (widths < .028)]
    assert len(widths) >= 5
    # Width measured along X; scale the centre boards to the actual 3.2 m passage.
    count = round(LENGTH / (np.median(widths) * 20))
    widths = np.resize(widths, count)
    widths *= LENGTH / widths.sum()
    left = -HALF
    for width in widths:
        x = left + width * .5
        a = width * .5
        h = c.rnd(.165, .20)
        d = c.rnd(1.675, 1.735)
        bevel = .014
        profile = [(-a, -.026), (-a, -h+.025), (-a+.024, -h), (a-.024, -h),
                   (a, -h+.025), (a, -.026), (a-bevel, 0), (-a+bevel, 0)]
        c.path("Deck", "Maru", [[x, 0, -d], [x, 0, d]], profile, c.rnd(.68, .87), scale=.54)
        left += width
    # Continuous wooden backing just below the chamfers seals the joins, even
    # after vertex quantisation in Godot. It cannot change the gameplay shape.
    c.beam("Deck", "Maru", [0, -.076, 0], [LENGTH-.015, .084, 3.27], .58)
    print(len(widths), "boards; width range", widths.min(), widths.max())


def hangers():
    """The walkway stays level with the original surface. Only the handwork dips."""
    spacing = np.linspace(-ANCHOR, ANCHOR, 33)
    for side in SIDES:
        z = CABLE * side
        c.beam("Beams", "Pine", [0, -.32, 1.35 * side], [LENGTH, .32, .30], .79)
        c.beam("Beams", "Pine", [0, .065, 1.68 * side], [LENGTH, .145, .15], .72)
        # One heavy hawser and a separate hand line. Ease the latter between ties.
        xs = np.linspace(-ANCHOR, ANCHOR, 129)
        rail = 1.01 + .041 * np.cos(np.arange(len(xs)) * math.pi * .5)
        height = 1.28 + (CROWN - 1.28) * (xs / ANCHOR) ** 2
        # A three-strand lay with low relief so the cable stays whole at distance.
        c.tube("Ropes", "Maru", np.column_stack((xs, rail, xs*0+z)), .054, .58, 8)
        x = np.linspace(-ANCHOR, ANCHOR, 769)
        y = 1.28 + (CROWN - 1.28) * (x / ANCHOR) ** 2
        angle = np.arange(12) * (math.tau / 12)
        phase = angle + np.arange(len(x))[:, None] * math.pi / 12
        r = np.where(np.arange(12) % 4 == 0, .085, .108)
        strand = np.stack((r*np.cos(phase), r*np.sin(phase)), axis=2)
        c.path("Ropes", "Maru", np.column_stack((x, y, x*0+z)), strand, .66, soft=True, scale=.33)
        for i, x in enumerate(spacing[1:-1], 1):
            top = height[i*4]
            c.tube("Ropes", "Maru", [[x, -.30, z], [x, 1.05, z], [x, top, z]], .039, .68, 7, up=X)
            # Two short lashings sit across the crown, one on the hand rope.
            for y, r in [(top, .132), (1.05, .077), (-.18, .082)]:
                tilt = .036 if i % 2 else -.036
                c.tube("Bindings", "Pine", [[x-.074, y-tilt, z], [x+.074, y+tilt, z]], r, .56, 8)
            c.tube("Bindings", "Maru", [[x, top-.22, z], [x, top-.09, z]], .065, .76, 8, up=X)
    for x in spacing:
        c.beam("Beams", "Pine", [x, -.265, 0], [.21, .21, 3.92], c.rnd(.68, .84))
    for end in SIDES:
        c.tube("Beams", "Pine", [[end*ANCHOR, -.38, -2.63], [end*ANCHOR, -.38, 2.63]],
               .26, .8, 12, soft=False)
        # Short granite abutment under the end of the sill; never a pier in the ravine.
        for row in range(2):
            for i in range(-1, 2):
                c.stone("Piers", end * (HALF-.38), .99*i, -1.26+row*.36, 1.42, 1.0, .36)


def check_closed(candidate):
    """Check the file after float32 export, welding positions across UVs and hard edges."""
    doc, load, _ = _glb(candidate.read_bytes())
    for mesh in doc["meshes"]:
        for surface in mesh["primitives"]:
            positions = load(surface["attributes"]["POSITION"])
            v, weld = np.unique(positions, axis=0, return_inverse=True)
            t = weld[load(surface["indices"]).ravel()].reshape(-1, 3)
            a, b, d = v[t].transpose(1, 0, 2)
            area = np.linalg.norm(np.cross(b - a, d - a), axis=1)
            sides = t[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
            _, counts = np.unique(np.sort(sides, axis=1), axis=0, return_counts=True)
            if (area <= 1e-9).any() or (counts != 2).any() or len(np.unique(sides, axis=0)) != len(sides):
                raise ValueError(f"{mesh['name']}: collapsed face, open seam or duplicate directed edge")


def build(source, dest):
    random.seed(318)
    c.groups.clear()
    v, f = read_sculpt(source, SOURCE)
    post(v, f)
    boards(v)
    hangers()
    with TemporaryDirectory(dir=dest.parent) as tmp:
        candidate = Path(tmp) / dest.name
        c.write(candidate, True, scene="Gureum", generator="Saejae / Garangipgol east bridge",
                palette=["Pine", "Maru", "Granite"])
        check_closed(candidate)
        candidate.replace(dest)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    build(args.source, args.output)
