#!/usr/bin/env python3
import itertools
import json
import sys
from pathlib import Path

import numpy as np

root = Path(sys.argv[1])
a, b = root / "before", root / "after"
geo = json.loads((a / "geom.json").read_text())
origin = np.asarray(geo["origin"])
cell = geo["cell"]


def load(base):
    return (
        np.fromfile(base / "heights.f32", dtype="<f4")
        .reshape(geo["size"][::-1])
        .astype(float)
    )


ha, hb = load(a), load(b)


def plane(h, xz):
    coord = (xz - origin) / cell
    i, j = np.floor(coord).astype(int).T
    u, v = (coord - np.floor(coord)).T
    A = h[j, i]
    B = h[j, i + 1]
    C = h[j + 1, i]
    D = h[j + 1, i + 1]
    diag = np.abs(A - D) <= np.abs(B - C)
    dx = np.where(
        diag, np.where(u >= v, B - A, D - C), np.where(u + v <= 1, B - A, D - C)
    )
    dz = np.where(
        diag, np.where(u >= v, D - B, C - A), np.where(u + v <= 1, C - A, D - B)
    )
    y = np.where(
        diag | (u + v <= 1), A + dx * u + dz * v, D + dx * (u - 1) + dz * (v - 1)
    )
    slope = np.degrees(np.arctan2(np.hypot(dx, dz), cell))
    return y, slope


def stats(xz):
    if not len(xz):
        return {}
    y0, s0 = plane(ha, xz)
    y1, s1 = plane(hb, xz)
    dy = abs(y1 - y0)
    ds = abs(s1 - s0)
    return {
        "samples": len(dy),
        "dy_max_m": float(dy.max()),
        "dy_count": int((dy > 0).sum()),
        "dy_over_1mm": int((dy > 0.001).sum()),
        "dy_peak_xz": xz[int(dy.argmax())].tolist() if dy.max() > 0 else None,
        "slope_change_max_deg": float(ds.max()),
        "new_slope_max_deg": float(s1.max()),
        "walkability_flip_count": int(((s0 <= 40) != (s1 <= 40)).sum()),
    }


def rect(x, z, hw, hd, yaw, step=0.05):
    u, v = np.meshgrid(
        np.linspace(-hw, hw, 1 + round(2 * hw / step)),
        np.linspace(-hd, hd, 1 + round(2 * hd / step)),
    )
    r = np.deg2rad(yaw)
    return np.column_stack(
        [
            (x + u * np.cos(r) + v * np.sin(r)).ravel(),
            (z + v * np.cos(r) - u * np.sin(r)).ravel(),
        ]
    )


def pad_samples(poly, step):
    p = np.asarray(poly)[:, :2]
    loop = np.vstack((p, p[0]))
    x, z = np.meshgrid(
        np.arange(p[:, 0].min(), p[:, 0].max() + step / 2, step),
        np.arange(p[:, 1].min(), p[:, 1].max() + step / 2, step),
    )
    x, z = x.ravel(), z.ravel()
    inside = np.zeros(len(x), dtype=bool)
    minimum = np.full(len(x), np.inf)
    for (a, b), (c, d) in itertools.pairwise(loop):
        if d != b:
            inside ^= ((b > z) != (d > z)) & (x < (c - a) * (z - b) / (d - b) + a)
        weight = np.clip(
            ((x - a) * (c - a) + (z - b) * (d - b)) / ((c - a) ** 2 + (d - b) ** 2),
            0,
            1,
        )
        dist = np.hypot(x - a - weight * (c - a), z - b - weight * (d - b))
        minimum = np.minimum(minimum, dist)
    xz = np.column_stack([x, z])
    return (
        xz[inside | (minimum < 1e-8)],
        xz[inside & (minimum >= 0.35)],
        xz[(minimum <= 0.35)],
    )


data = {
    "gate12x4": stats(rect(-240, -362, 6, 2, 80)),
    "gate_plus_radius": stats(rect(-240, -362, 6.35, 2.35, 80)),
}
for k, p in geo["props"].items():
    if k in ["f_prayer", "f_plinth", "f_fox1", "f_stone2"]:
        data[k + "_nearby"] = stats(rect(p[0][0], p[0][2], 2.55, 2.55, 0))
for key, points in zip(
    ["f_p3", "f_p3_inset_35cm", "f_p3_edge_band_35cm"],
    pad_samples(geo["yards"]["f_p3"], 0.10),
):
    data[key] = stats(points)
pts = np.asarray(geo["trails"]["f_f10"])
center = pts[:, :2]
dirs = np.gradient(center, axis=0)
norm = (
    np.column_stack([-dirs[:, 1], dirs[:, 0]]) / np.linalg.norm(dirs, axis=1)[:, None]
)
for radius in [1, 3.5, 4.65, 5, 5.35]:
    offset = np.linspace(-radius, radius, 1 + round(2 * radius / 0.05))
    stripe = (center[:, None, :] + norm[:, None, :] * offset[None, :, None]).reshape(
        -1, 2
    )
    data["f_f10_" + str(radius) + "m"] = stats(stripe)
for p in (root / "traces").glob("*.npz"):
    with np.load(p) as raw:
        data[p.stem] = stats(raw["pos"][:, [0, 2]])
out = root / "fringe.json"
out.write_text(json.dumps(data, indent=2))
for k, r in data.items():
    print(
        k,
        r["samples"],
        round(r["dy_max_m"], 6),
        r["dy_count"],
        r["dy_over_1mm"],
        round(r["slope_change_max_deg"], 4),
        r["walkability_flip_count"],
    )
