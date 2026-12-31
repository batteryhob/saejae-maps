"""Check static tree triangles against pavilion roofs in Godot placement surveys.

Use fresh <map>.bin files from tools/woodland/placement/runtime/survey.gd.
Includes the entire leaf cards and all three forest LODs. Screen outlines,
seasonal snow and wind animation are outside this geometry check.
"""

import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np
from eaves import ROOT, read_glb, require

sys.path.insert(0, str(ROOT))
from tools.woodland.placement.refit.bins import Survey, bend, shape

# Known bad placements, before clearing the eaves. Never read by the game.
PREVIOUS = {
    "b": [-15, 135.854, -294, -92, 0.97],
    "f": [56, 66.03, -109, 0, 0.97],
    "g": [47, 142, -127, 105, 0.97],
    "h": [76, 210.004, -125, 105, 0.97],
}


def intersects(a, tiles):
    """Triangle SAT, including in-plane edge normals for coplanar faces."""
    p = np.roll(a, 1, axis=1) - a
    q = np.roll(tiles, 1, axis=1) - tiles
    u = np.cross(p[:, :1], p[:, 1:2])
    v = np.cross(q[:, :1], q[:, 1:2])
    edges = np.cross(p[:, :, None], q[:, None]).reshape(-1, 9, 3)
    axes = np.concatenate((u, v, edges, np.cross(u, p), np.cross(v, q)), axis=1)
    left = axes @ a.transpose(0, 2, 1)
    right = axes @ tiles.transpose(0, 2, 1)
    overlap = (left.max(2) >= right.min(2)) & (right.max(2) >= left.min(2))
    return overlap.all(1)


def clusters(faces):
    """Split the roof on the widest axis to keep each tile query local."""
    if len(faces) <= 64:
        yield faces
        return
    centers = faces.mean(axis=1)
    axis = np.ptp(centers, axis=0).argmax()
    mid = len(faces) // 2
    order = centers[:, axis].argpartition(mid)
    yield from clusters(faces[order[:mid]])
    yield from clusters(faces[order[mid:]])


def check(survey, roof, pose):
    x, y, z, degrees, scale = pose
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    world = roof @ np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]]) * scale + [x, y, z]
    chunks = list(clusters(world))
    low = np.array([group.min((0, 1)) for group in chunks])
    high = np.array([group.max((0, 1)) for group in chunks])
    bottom, top = low.min(0), high.max(0)
    extents, roots = {}, {}
    hits = [0, 0, 0]
    for row in survey.rows:
        key, mesh, flags, transform, data = row
        if flags:  # Skip stones, hand-placed crest props and locked scenery.
            continue
        tier = int(key.split("_")[1])
        root = tuple(transform[0])
        roots[root] = roots.get(root, 0) | (1 << tier)
        # Reuse the local box across identical models and crown profiles.
        profile = mesh, float(data[3])
        if profile not in extents:
            verts = np.vstack([v for _, v, _, _ in survey.meshes[mesh][1]])
            extents[profile] = np.abs(bend(verts, data[3])).max(0)
        reach = extents[profile] @ np.abs(transform[1:])
        if (root + reach < bottom).any() or (root - reach > top).any():
            continue
        for vertices, indices, _ in shape(survey, row):
            faces = vertices[indices]
            lo, hi = faces.min(1), faces.max(1)
            pick = ((lo <= top) & (hi >= bottom)).all(1)
            if not pick.any():
                continue
            faces, lo, hi = faces[pick], lo[pick], hi[pick]
            touching = np.zeros(len(faces), dtype=bool)
            groups = ((low <= hi.max(0)) & (high >= lo.min(0))).all(1)
            for j in np.flatnonzero(groups):
                ids = np.flatnonzero(
                    ~touching & ((lo <= high[j]) & (hi >= low[j])).all(1)
                )
                if not len(ids):
                    continue
                tiles = chunks[j]
                close = (lo[ids, None] <= tiles.max(1)) & (
                    hi[ids, None] >= tiles.min(1)
                )
                a, b = np.where(close.all(2))
                if len(a):
                    keep = intersects(faces[ids[a]], tiles[b])
                    touching[ids[a[keep]]] = True
            hits[tier] += int(touching.sum())
    require(roots and set(roots.values()) == {7}, "Incomplete tree LOD survey")
    return hits, roots


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    parser.add_argument("--negative", action="store_true")
    args = parser.parse_args()
    sites = json.loads((ROOT / "jeongja/sites.json").read_text())
    parts, _ = read_glb(ROOT / "jeongja/jeongja.glb")
    below = {"Steps", "Frame", "Piers", "Posts", "Brackets", "Maru", "Joists", "Rails"}
    roof = np.vstack(
        [a for name in sorted(parts.keys() - below) for a in parts[name].values()]
    )
    for path in args.files:
        key = path.stem
        require(key in sites, f"No installed pavilion for {key}")
        survey = Survey(path)
        hits, roots = check(survey, roof, sites[key]["pose"])
        moves = json.loads((ROOT / "art/shared/groves" / f"{key}.json").read_text())
        require(
            all(tuple(np.float32(r[2:])) in roots for r in moves),
            f"Wrong survey for {key}",
        )
        print(key, "roots", len(roots), "intersections per LOD", hits)
        require(not any(hits), f"Branches or leaves inside {key} roof")
        if args.negative and key in PREVIOUS:
            bad, _ = check(survey, roof, PREVIOUS[key])
            require(all(bad), f"Undetected old roof overlap on {key}")
            print("rejected", key, PREVIOUS[key], bad)


if __name__ == "__main__":
    main()
