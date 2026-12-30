"""Fit Higgsfield 07fc455a-0322-416f-87e2-0873c48d57a7 to the A–I cave solids."""

import argparse
import sys
from pathlib import Path

import fast_simplification as fs
import numpy as np
from scipy.interpolate import PchipInterpolator

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hongye"))
import fit

SOURCE_SHA = "37da5a2a514086cb8766007fa34d4c956898dfbc6fa183680f0c076c048a1478"


def carve(v):
    # The gray model already has a chamber. Its opening looks along +X.
    # Place the mouth on -Z, centred on the walkable strip of the collision.
    depth, height, side = v.T
    x = side + 0.005
    xx = np.sign(x) * PchipInterpolator(
        [0.0, 0.12, 0.184, 0.242, 0.42, 0.51], [0.0, 1.04, 1.52, 1.82, 2.45, 2.67]
    )(abs(x))
    # Sink the plinth under the terrain and retain the rounded top of the arch.
    yy = PchipInterpolator(
        [-0.43, -0.394, -0.345, -0.30, -0.10, 0.016, 0.065, 0.24, 0.43],
        [-0.96, -0.57, -0.095, 0.32, 1.96, 2.58, 2.81, 3.49, 4.02],
    )(height)
    zz = PchipInterpolator(
        [-0.44, -0.378, -0.27, -0.12, 0.015, 0.066, 0.13, 0.438],
        [-2.57, -2.35, -1.84, -0.78, 0.44, 1.19, 1.55, 2.57],
    )(-depth)
    return np.c_[xx, yy, zz]


def build(source, target):
    v, f = fit.read_sculpt(source, SOURCE_SHA)
    data, f = fs.simplify(carve(v), f.astype(np.int32), target_count=46000, agg=5.0)
    tri = data[f]
    keep = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) > 1e-8
    verts, f = np.unique(f[keep], return_inverse=True)
    data = data[verts]
    f = f.reshape(-1, 3)
    n, occ = fit.relief(data, f)
    n[np.linalg.norm(n, axis=1) < 0.9] = [0.0, 1.0, 0.0]
    x, y, z = data.T
    # Ink sinks into the chisel cuts and into the interior, not across the crown.
    cave = (
        (1.0 - fit.smooth(1.48, 1.94, abs(x)))
        * (1.0 - fit.smooth(2.63, 3.04, y))
        * (1.0 - fit.smooth(1.64, 1.97, z))
    )
    shade = 0.24 + 0.74 * fit.smooth(-2.28, 0.96, z)
    c = (
        0.93
        - 0.68 * occ
        - 0.21 * fit.smooth(-0.3, 0.8, -n[:, 1])
        - 0.11 * (1.0 - fit.smooth(-0.16, 0.5, y))
    )
    c = np.clip(c * (1.0 - cave * shade), 0.018, 1.0)
    uv = np.c_[x + 0.43 * z, y + 0.85 * z] / [2.62, 3.25]
    fit.common.groups.clear()
    fit.common.push("Rock", "Granite", data, uv, np.c_[c, c, c], f, n)
    fit.common.write(
        target, True, scene="Grotto", generator="Saejae / fitted cave", palette=["Granite"]
    )
    print("bounds", data.min(0), data.max(0), "triangles", len(f))
    # Keep the visible walk as clear as the original collision volume.
    inside = (abs(x) < 1.07) & (y > -0.32) & (y < 2.08) & (z < 1.10)
    if inside.any():
        raise ValueError(f"{inside.sum()} interior vertices reach the path: {data[inside][:4]}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("target", type=Path)
    args = cli.parse_args()
    if args.target.resolve() == args.source.resolve():
        cli.error("Use a separate output file.")
    build(args.source, args.target)
