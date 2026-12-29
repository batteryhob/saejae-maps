"""Consume placement/solver/solve.cpp output. Remove risky decorations instead of flattening them."""
import json
import math
from pathlib import Path
import struct

from scipy.spatial import cKDTree


def root(row):
    return struct.pack("<ff", row[1], row[2])


def write(folder, name, data):
    (folder / name).write_text(json.dumps(data, separators=(",", ":"), sort_keys=True) + "\n")


def check_spacing(adults, young):
    stems = adults + [[f"{k}_0_{int(v)}", x, z] for k, x, z, _, _, v in young]
    near = cKDTree([row[1:3] for row in stems])
    for a, b in near.query_pairs(9.0):
        distance = math.dist(stems[a][1:3], stems[b][1:3])
        if distance < 2.8 or (distance < 9.0 and stems[a][0] == stems[b][0]):
            raise ValueError(f"Adjacent or repeated tree shapes: {stems[a]}, {stems[b]}")


def fit(folder, report):
    trees = {}
    stones = {}
    omit = set()
    rows = json.loads((folder / "siting.json").read_text())
    edge = json.loads((folder / "edge.json").read_text())
    remaining = set(map(root, rows["trees"] + edge["young"]))
    count, *rest = Path(report).read_text().splitlines()
    if not count.startswith("COUNT ") or int(count.split()[1]) != len(remaining):
        raise ValueError(f"{count}: solver and placement table disagree")
    for line in rest:
        kind, x, z, _, *args = line.split()
        xy = float(x), float(z)
        point = struct.pack("<ff", *xy)
        if kind == "TREE":
            _, success, *params = args
            if point not in remaining:
                raise ValueError(f"Unknown tree {xy}")
            transform = list(map(float, params))
            if success != "1" or math.hypot(*transform[:2]) < .799:
                omit.add(point)
                continue
            trees[point] = [*xy, *transform]
        elif kind == "STONE":
            # Remove individual conflicting chips. The original ground contact
            # then remains correct for every piece of scree still visible.
            stones[point] = [*xy, 0]
        else:
            raise ValueError(line)
    pinned = len(rows["trees"]) + len(edge["young"]) - int(rows["stats"]["kept"]["tree"])
    if pinned < 0 or any(root(r) in omit for r in rows["trees"][:pinned]):
        raise ValueError("A fixed pine requires individual inspection")
    rows["trees"] = [r for r in rows["trees"] if root(r) not in omit]
    edge["young"] = [r for r in edge["young"] if root(r) not in omit]
    check_spacing(rows["trees"], edge["young"])
    totals = rows["stats"]["selected"]
    totals.update(trees=len(rows["trees"]), young=len(edge["young"]), outcrops=len(rows["stones"]) - len(stones))
    rows["stats"]["fit"] = dict(omitted=len(omit), fitted=len(trees), removed_stones=len(stones))
    write(folder, "siting.json", rows)
    write(folder, "edge.json", edge)
    write(folder, "clearance.json", dict(trees=list(trees.values()), stones=list(stones.values())))
    print(rows["map"], totals, rows["stats"]["fit"])
