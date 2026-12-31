"""Fit the untextured Higgsfield stone lamp, reusing the gate and bridge brush pipeline."""

import argparse
import sys
from pathlib import Path

import fast_simplification as fs
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hongye"))
from fit import common, read_sculpt, relief, smooth

# The offsets below belong to this particular six-window maquette.
SOURCE = "c0839e307be5fa80ed505d290ed00ac52fef2c1d497fd271797f47e6bb80d865"


def fit(source, output):
    points, faces = read_sculpt(source, SOURCE)
    # Centre the carved shaft, turn the open window toward local +Z, keep Y plumb.
    x, y, z = points.T
    points = 2.50 * np.c_[z + 0.001, y + 0.5, 0.0035 - x]
    # Extend just the lower, undecorated plinth down into the sloped gate approach.
    points[:, 1] -= 0.36 * (1.0 - smooth(-0.49, -0.44, y))
    points, faces = fs.simplify(points, faces.astype(np.int32), target_count=22000, agg=5.0)
    tri = points[faces]
    areas = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1)
    used, remap = np.unique(faces[areas > 1e-8], return_inverse=True)
    points, faces = points[used], remap.reshape(-1, 3)
    normals, hollows = relief(points, faces)
    normals[np.linalg.norm(normals, axis=1) < 0.9] = [0.0, 1.0, 0.0]
    x, y, z = points.T
    # Reserve the darkest ink for lotus grooves, the roof underside and the footing.
    value = 0.96 - 1.55 * hollows - 0.18 * smooth(0.06, 0.75, -normals[:, 1])
    value -= 0.20 * (1.0 - smooth(-0.10, 0.20, y))
    value = np.clip(value, 0.33, 1.0)
    uv = np.c_[x + 0.56 * z, y + 0.87 * z] / [1.32, 1.76]
    common.groups.clear()
    common.push("Stone", "Granite", points, uv, np.c_[value, value, value], faces, normals)
    common.write(
        output,
        True,
        scene="Seokdeung",
        generator="Saejae / fitted lantern",
        palette=["Granite"],
    )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    target = args.output / "lantern.glb"
    if target.resolve() == args.source.resolve():
        cli.error("Use a separate directory for the fitted lantern.")
    fit(args.source, target)
