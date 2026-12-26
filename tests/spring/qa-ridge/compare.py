#!/usr/bin/env python3
"""Compare two actual terrain snapshots. No map data is edited here."""

import itertools
import json
import math
import sys
from pathlib import Path

import numpy as np
from scipy.ndimage import find_objects, label
from scipy.spatial import cKDTree

root = Path(sys.argv[1])
base = root / "before"
trial = root / "after"
target = root / "comparison.json"


def read(base, n):
    return json.loads((base / n).read_text())


def load(base):
    d = read(base, "geom.json")
    square = np.fromfile(base / "heights.f32", dtype="<f4").reshape(d["size"][::-1])
    assert np.isfinite(square).all()
    rays = {r["label"]: r for r in read(base, "f-sight.json")["records"]}
    return d, square, rays


a, h0, r0 = load(base)
b, h1, r1 = load(trial)
assert all(a[k] == b[k] for k in ["field", "origin", "size", "cell"])
origin = np.array(a["origin"])
cell = a["cell"]
fuzz = cell * 2**0.5 / 2


def rounded(x):
    if type(x) == dict:
        return {k: rounded(v) for k, v in x.items()}
    if type(x) == list:
        return [rounded(v) for v in x]
    if isinstance(x, np.ndarray):
        return rounded(x.tolist())
    if isinstance(x, np.generic):
        return rounded(x.item())
    if type(x) == float:
        return round(x, 5)
    return x


def triangles(h):
    return abs(h[:-1, :-1] - h[1:, 1:]) <= abs(h[:-1, 1:] - h[1:, :-1])


delta = h1 - h0
diff = delta != 0
cells = diff[:-1, :-1] | diff[1:, 1:] | diff[1:, :-1] | diff[:-1, 1:]
flips = triangles(h0) != triangles(h1)
assert (flips <= cells).all()


def cell_xz(mask):
    return (np.argwhere(mask)[:, ::-1] + 0.5) * cell + origin


changes = cell_xz(cells)
tree = cKDTree(changes)


def bbox(points):
    if not points.size:
        return None
    return [points.min(axis=0) - cell * 0.5, points.max(axis=0) + cell * 0.5]


def atpos(flat):
    j, i = np.unravel_index(flat, h0.shape)
    return [origin[0] + i * cell, origin[1] + j * cell]


components = []
lbl, nlabels = label(cells, np.ones((3, 3)))
for i, (y, x) in enumerate(find_objects(lbl), start=1):
    index = lbl[y, x] == i
    points = cell_xz(index) + cell * np.array([x.start, y.start])
    part = delta[y.start : y.stop + 1, x.start : x.stop + 1]
    components.append(
        {
            "cells": int(index.sum()),
            "xz": bbox(points),
            "min": part.min(),
            "max": part.max(),
        }
    )
components.sort(key=lambda c: -c["cells"])
out = {
    "base": read(base, "summary.json")["source_hashes"]["maps/f_data.gd"],
    "trial": read(trial, "summary.json")["source_hashes"]["maps/f_data.gd"],
    "grid": a["size"],
    "spacing_m": cell,
    "changed_vertices": int(diff.sum()),
    "over_1mm": int((abs(delta) > 0.001).sum()),
    "changed_cells": int(cells.sum()),
    "diagonal_flips": int(flips.sum()),
    "delta_range_m": [delta.min(), delta.max()],
    "max_at": atpos(np.argmax(delta)),
    "min_at": atpos(np.argmin(delta)),
    "bounds_xz": bbox(changes),
    "component_count": nlabels,
    "components_top": components[:15],
    "nonterrain_changes": {
        k: len(b[k])
        for k in ["yards", "walls", "solids", "links", "arenas", "marks"]
        if a[k] != b[k]
    },
    "props_moved": {
        k: [p, b["props"].get(k)]
        for k, p in a["props"].items()
        if b["props"].get(k) != p
    },
    "trails": {},
    "pads": {},
    "guards": {},
    "rays": {},
    "frames": {},
    "overlap": {},
}


def linesample(path, step=0.45):
    points = np.asarray(path, dtype=float)
    lines = []
    for p, q in itertools.pairwise(points):
        count = max(1, math.ceil(np.linalg.norm(q - p) / step))
        lines.append(np.linspace(p, q, num=count + 1))
    return np.concatenate(lines)


def measures(xz, r=0, pad=0):
    xz = np.asarray(xz, dtype=float).reshape((-1, 2))
    if len(changes) == 0:
        return {"samples": len(xz), "changed_box_candidates": 0}
    dist, hit = tree.query(xz)
    margin = dist - fuzz - r - pad
    loc = np.argmin(margin)
    return {
        "samples": len(xz),
        "margin_lower_bound_m": margin[loc],
        "nearest_sample": xz[loc],
        "nearest_cell_center": changes[hit[loc]],
        "changed_box_candidates": int((margin <= 0).sum()),
    }


def store(section, key, record):
    out[section][key] = record
    if record.get("changed_box_candidates", 0) > 0:
        out["overlap"].setdefault(section, []).append(key)


for key, path in a["trails"].items():
    traced = np.asarray(path)
    other = np.asarray(b["trails"][key])
    assert np.array_equal(traced[:, :4], other[:, :4]), key
    xz = traced[:, :2]
    gap = np.linalg.norm(np.diff(xz, axis=0), axis=1).max() * 0.5
    width = np.maximum(traced[:, 2], traced[:, 3])
    gradient = np.max(np.abs(np.diff(width))) * 0.5
    sample = measures(xz, width + 0.35, gap + gradient)
    sample.update(
        center_height_diffs=int((traced[:, 4] != other[:, 4]).sum()),
        center_max_abs_m=np.abs(traced[:, 4] - other[:, 4]).max(),
        body=measures(xz, 0.35, gap),
        camera_circle=measures(xz, 10.45, gap),
    )
    store("trails", key, sample)
for key, poly in a["yards"].items():
    p = np.array(poly)[:, :2]
    loop = np.vstack((p, p[0]))
    edge = linesample(loop)
    record = measures(edge, 0.35, 0.225)
    interior = np.zeros(len(changes), dtype=bool)
    for (x, z), (u, v) in itertools.pairwise(loop):
        if v != z:
            interior ^= ((z > changes[:, 1]) != (v > changes[:, 1])) & (
                changes[:, 0] < (u - x) * (changes[:, 1] - z) / (v - z) + x
            )
    record["changed_centres_inside"] = int(interior.sum())
    record["changed_box_candidates"] += record["changed_centres_inside"]
    store("pads", key, record)
for k, (x, z, r) in a["arenas"].items():
    store("guards", k, measures([[x, z]], r + 0.35))
for k, wall in a["walls"].items():
    path = linesample(np.asarray(wall["line"])[:, :2])
    store("guards", k, measures(path, max(wall["apron"], 9) + 0.35, 0.225))
for k, (p, q, w) in a["links"].items():
    store("guards", k, measures(linesample([p, q]), w / 2 + 0.35, 0.225))
for k, solid in a["solids"].items():
    s = solid["size"]
    store(
        "guards",
        k,
        measures(
            np.asarray(solid["at"])[:, [0, 2]], 0.5 * math.hypot(s[0], s[2]) + 0.35
        ),
    )
for k, (p, kind, width) in a["props"].items():
    store("guards", k, measures([[p[0], p[2]]], max(width * 0.5, 2.2) + 0.35))
for k, p in a["marks"].items():
    store("guards", k, measures([[p[0], p[2]]], 0.35))
for k, v in r0.items():
    t = r1[k]
    eye = [np.array(v["from"]) + [0, 1.6, 0], v["to"]]
    cam = [np.array(v["camera_pos"]), v["to"]]

    def raycheck(pair):
        line = linesample(pair, 0.5)
        rec = measures(line[:, [0, 2]], 0.2, 0.25)
        rec["eye_above_envelope_min"] = None
        if len(changes):
            d, ids = tree.query(line[:, [0, 2]])
            candidate = d <= fuzz + 0.45
            if candidate.any():
                mask = np.argwhere(cells)[ids[candidate]]
                j, i = mask.T
                tops = np.maximum.reduce(
                    [
                        h[j + y, i + x]
                        for y, x in [(0, 0), (0, 1), (1, 0), (1, 1)]
                        for h in (h0, h1)
                    ]
                )
                rec["eye_above_envelope_min"] = (line[candidate, 1] - tops).min()
        return rec

    out["rays"][k] = {
        "eye": raycheck(eye),
        "camera": raycheck(cam),
        "desired": v["desired"],
        "frame_match": v["in_frame"] == t["in_frame"],
        "eye_match": v["contract"]["clear"] == t["contract"]["clear"],
        "camera_match": v["observer"]["clear"] == t["observer"]["clear"],
        "camera_move_m": np.linalg.norm(np.asarray(v["camera_pos"]) - t["camera_pos"]),
        "target_move_m": np.linalg.norm(np.asarray(v["to"]) - t["to"]),
        "collider_before": v["contract"].get("collider"),
        "collider_after": t["contract"].get("collider"),
        "gap_before": v["contract"]["gap"],
        "gap_after": t["contract"]["gap"],
        "verified": v["matched"] and t["matched"],
    }
out["ray_changes"] = [
    k
    for k, s in out["rays"].items()
    if not (s["frame_match"] and s["eye_match"] and s["camera_match"] and s["verified"])
    or s["camera_move_m"] > 0.001
    or s["target_move_m"] > 0.001
]
out["ray_candidates"] = [
    k
    for k, s in out["rays"].items()
    if s["eye"]["changed_box_candidates"] or s["camera"]["changed_box_candidates"]
]
for cache in sorted((root / "traces").glob("*.npz")):
    with np.load(cache) as data:
        points = data["pos"]
        ticks = data["tick"]
    if not len(points):
        continue
    xz = points[:, [0, 2]]
    motion = measures(xz, 0.35)
    motion["camera_circle"] = measures(xz, 10.45)
    motion["ticks"] = [ticks.min(), ticks.max()]
    store("frames", cache.stem, motion)
target.write_text(json.dumps(rounded(out), ensure_ascii=False, indent=2))
print(
    json.dumps(
        rounded(
            {
                key: value
                for key, value in out.items()
                if key
                not in ("trails", "pads", "guards", "rays", "frames", "components_top")
            }
        ),
        ensure_ascii=False,
    )
)
print(
    "camera candidates",
    [
        (name, d["samples"], d["camera_circle"]["changed_box_candidates"])
        for name, d in out["frames"].items()
    ],
)
