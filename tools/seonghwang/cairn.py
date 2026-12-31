"""Fit Higgsfield a270f412-f180-468b-b0f0-e6c9677055b9 to the existing wish stack."""

import argparse
import sys
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hongye"))
import fit

SOURCE_SHA = "472e6036bc14f8d3ee0060e6303922a388f05292821bbbe02449c772e5d3ce5a"
SEAT = 0.62


def build(source, target):
    v, f = fit.read_sculpt(source, SOURCE_SHA)
    x, y, z = v.T
    # Keep the sculpt's continuous joints. Widen the waist beneath the cap
    # and shift its shoulder off centre, leaving the bottom inside the old footprint.
    waist = fit.smooth(-0.06, 0.08, y) * (1.0 - fit.smooth(0.18, 0.31, y))
    cap = fit.smooth(0.18, 0.33, y)
    xx = x * (0.78 + 0.12 * waist - 0.095 * cap) + 0.048 * waist
    zz = z * (0.67 + 0.067 * waist - 0.026 * cap) - 0.026 * waist + 0.05 * waist * x
    yy = PchipInterpolator(
        [-0.56, -0.36, 0.0, 0.24, 0.48, 0.56], [-0.14, 0.01, 0.231, 0.427, 0.591, SEAT]
    )(y)
    # Plane only the centre of the upper face. Preserve the hewn perimeter.
    seat = (1.0 - fit.smooth(0.32, 0.46, np.hypot(xx, zz))) * fit.smooth(0.44, 0.51, y)
    yy += (SEAT - yy) * seat
    data = np.c_[xx, yy, zz]
    f = fit.clean_shell(f)
    n, occ = fit.relief(data, f)
    c = 0.91 + 0.085 * cap - 0.74 * occ - 0.16 * fit.smooth(0.0, 0.68, -n[:, 1])
    c -= 0.21 * (1.0 - fit.smooth(-0.035, 0.13, yy))
    uv = np.c_[xx + 0.43 * zz, yy + 0.85 * zz] / [0.94, 1.24]
    fit.write_granite(
        target,
        "Cairn",
        "Saejae / fitted seonangdol",
        {"Seonang": f},
        data,
        n,
        uv,
        np.clip(c, 0.2, 1.0),
    )
    print("bounds", data.min(0), data.max(0), "triangles", len(f))


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("target", type=Path)
    args = cli.parse_args()
    if args.target.resolve() == args.source.resolve():
        cli.error("Use a separate output file.")
    build(args.source, args.target)
