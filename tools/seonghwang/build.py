"""Fit the open cabinet from Higgsfield ed1551a8-9f15-4b1b-a906-cb04db096ef0."""

import argparse
import sys
from pathlib import Path

import fast_simplification as fs
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hongye"))
from fit import common, read_sculpt, relief, smooth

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
    # Accumulate ink on the inner boards, between round tiles and under the eaves.
    hollow = (1 - smooth(-0.19, 0.28, z)) * (1 - smooth(0.39, 0.50, abs(x)))
    hollow *= smooth(0.78, 0.9, y) * (1 - smooth(1.45, 1.59, y))
    ink = 1.6 * occ + 0.57 * hollow + 0.16 * smooth(0.25, 0.93, -n[:, 1])
    ink += 0.23 * (1 - smooth(0.0, 0.36, y))
    c = np.clip(0.91 - ink, 0.12, 1.0)
    colour = np.c_[c, c, c]
    grain = np.c_[x + z * 0.76, y + z * 0.12] / [0.59, 1.28]
    board = np.c_[y + z * 0.66, x + z * 0.21] / [0.50, 1.08]
    roof = np.c_[x + 0.15 * y, z + 0.62 * y] / [0.95, 1.2]
    h = y[f].mean(axis=1)
    common.groups.clear()
    for part, pigment, mask, uv in [
        ("Timber", "Pine", ((h < 0.773) | (h > 0.875)) & (h < 1.507), grain),
        ("Maru", "Maru", (h >= 0.773) & (h <= 0.875), board),
        ("Eaves", "Maru", (h >= 1.507) & (h < 1.599), board),
        ("Pantiles", "Giwa", h >= 1.599, roof),
    ]:
        i, ids = np.unique(f[mask], return_inverse=True)
        common.push(part, pigment, v[i], uv[i], colour[i], ids.reshape(-1, 3), n[i])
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
