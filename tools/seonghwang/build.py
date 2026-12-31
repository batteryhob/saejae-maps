"""Fit the open cabinet from Higgsfield ed1551a8-9f15-4b1b-a906-cb04db096ef0."""

import argparse
import random
import sys
from pathlib import Path

import fast_simplification as fs
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hongye"))
from fit import common, read_sculpt, relief, smooth
from shrine_roof import roof

SOURCE = "09ef62318e09e19a181c786712bb9ce763a15364239566290db65fdd6356df5b"


def build(source, output):
    raw, triangles = read_sculpt(source, SOURCE)
    # +X opening becomes +Z. Shelf top at 0.88 m. Extend only the four feet
    # beneath their lowest rails so they meet the ground on sloping paths.
    verts = raw[:, [2, 1, 0]] * [-2.08, 2.04, 2.08] + [-0.011, 1.02, 0]
    verts[:, 1] -= 0.21 * (1.0 - smooth(0, 0.115, verts[:, 1]))
    v, f = fs.simplify(verts, triangles.astype(np.int32), target_count=32000, agg=5.0)
    n, occ = relief(v, f)
    n[np.linalg.norm(n, axis=1) < 0.9] = [0, 1, 0]
    x, y, z = v.T
    # Accumulate ink on the inner boards and under the lintel.
    hollow = (1 - smooth(-0.19, 0.28, z)) * (1 - smooth(0.39, 0.50, abs(x)))
    hollow *= smooth(0.78, 0.9, y) * (1 - smooth(1.45, 1.59, y))
    ink = 1.6 * occ + 0.57 * hollow + 0.16 * smooth(0.25, 0.93, -n[:, 1])
    ink += 0.23 * (1 - smooth(0.0, 0.36, y))
    c = np.clip(0.91 - ink, 0.12, 1.0)
    colour = np.c_[c, c, c]
    grain = np.c_[x + z * 0.76, y + z * 0.12] / [0.59, 1.28]
    board = np.c_[y + z * 0.66, x + z * 0.21] / [0.50, 1.08]
    # Cut through the middle of the new lintel. Preserve full triangles below
    # the cut, including the original AO and both sets of wood-grain UVs.
    cut = 1.49
    heights = y[f]
    below = heights.max(axis=1) <= cut
    middle = heights.mean(axis=1)
    shelf = (middle >= 0.773) & (middle <= 0.875)
    common.groups.clear()
    for part, pigment, mask, uv in [
        ("Timber", "Pine", below & ~shelf, grain),
        ("Maru", "Maru", below & shelf, board),
    ]:
        i, ids = np.unique(f[mask], return_inverse=True)
        common.push(part, pigment, v[i], uv[i], colour[i], ids.reshape(-1, 3), n[i])

    # The simplified posts have long faces. Removing a whole crossing face
    # would open a crack down the side of the cabinet.
    data = np.column_stack((v, grain, colour, n))
    for tri in f[~below & (heights.min(axis=1) < cut)]:
        points = []
        for a, b in zip(data[tri], data[np.roll(tri, -1)]):
            if a[1] <= cut:
                points.append(a)
            if (a[1] - cut) * (b[1] - cut) < 0:
                points.append(a + (b - a) * ((cut - a[1]) / (b[1] - a[1])))
        p = np.array(points)
        faces = [[0, k, k + 1] for k in range(1, len(p) - 1)]
        common.push("Timber", "Pine", p[:, :3], p[:, 3:5], p[:, 5:8], faces, p[:, 8:])

    random.seed(318)
    roof()
    output.parent.mkdir(parents=True, exist_ok=True)
    common.write(
        output,
        True,
        scene="Seonghwang",
        generator="Saejae / Seonghwang",
        palette=["Pine", "Maru", "Giwa"],
    )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    if args.source.resolve() == args.output.resolve():
        cli.error("Use a new output file.")
    build(args.source, args.output)
