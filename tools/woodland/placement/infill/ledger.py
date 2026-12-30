"""맵 전용 식재 장부. A–C와 E–I는 siting.json, D는 물길 칸으로 나뉜 ledger.json이다. 고치지 않은 행은 그대로 둔다."""
import json
import math

import numpy as np
from scipy.spatial import cKDTree

STONES = ("slab", "stream", "shard", "gravel", "bedrock", "talus", "tor")


def f32(v):
    return float(np.float32(v))


def wild(x, z):
    """field.gd의 stand(). 이 값이 .78을 넘는 자리의 참나무는 봄에 벚나무가 된다."""
    return math.sin(.127 * x + .067 * z) + math.cos(.083 * z - .038 * x)


class Ledger:
    def __init__(self, art, m):
        self.m, self.art = m, art
        self.paths = {"clearance": art / m / "clearance.json", "edge": art / "shared/edge" / f"{m}.json", "groves": art / "shared/groves" / f"{m}.json",
                      "plan": art / "d/site/ledger.json" if m == "d" else art / m / "siting.json"}
        self.text = {k: p.read_text() for k, p in self.paths.items()}
        self.data = {k: json.loads(t) for k, t in self.text.items()}
        self.moves = {(f32(r[0]), f32(r[1])): r for r in self.data["groves"]}

    def rows(self):
        if self.m == "d":
            return [r for tile in self.data["plan"].values() for r in tile if r[0] not in STONES]
        return self.data["plan"]["trees"]

    def match(self, poses, pinned):
        """장부의 행과 실제로 선 자세를 잇는다."""
        rows = self.rows()
        spot = []
        for r in rows:
            move = self.moves.get((f32(r[1]), f32(r[2])))
            spot.append((move[2], move[4]) if move else (r[1], r[2]))
        tree = cKDTree(np.array([(p[2], p[3]) for p in poses]))
        used, out = set(), []
        for r, at in zip(rows, spot):
            d, n = tree.query(at)
            if d > 1.3 or n in used:  # clearance.gd가 비탈 아래로 1 m쯤 옮겨 세운 몇 그루까지 잇는다
                raise ValueError(f"{self.m}: no single standing tree for {r}")
            used.add(n)
            kind, variant, x, z, wide, tall = poses[n]
            fixed = any(math.hypot(r[1] - a, r[2] - b) < .06 for a, b in pinned)
            out.append(dict(row=r, kind=kind, variant=variant, x=x, z=z, wide=wide, tall=tall, fixed=fixed))
        return out

    def remove(self, tree):
        row, key = tree["row"], (f32(tree["row"][1]), f32(tree["row"][2]))
        if self.m == "d":
            for tile in self.data["plan"].values():
                tile[:] = [r for r in tile if r is not row]
        else:
            self.data["plan"]["trees"] = [r for r in self.data["plan"]["trees"] if r is not row]
        self.data["groves"] = [r for r in self.data["groves"] if (f32(r[0]), f32(r[1])) != key]
        self.data["clearance"]["trees"] = [r for r in self.data["clearance"]["trees"] if (f32(r[0]), f32(r[1])) != key]

    def add(self, tree):
        x, z = tree["x"], tree["z"]
        if self.m == "d":
            kind = "deciduous" if tree["kind"] == "cherry" else tree["kind"]
            row = [kind, x, z, tree["scale"], tree["angle"], tree["variant"]]
            self.data["plan"].setdefault(f"{math.floor(x / 10)},{math.floor(z / 10)}", []).append(row)
        else:
            row = [f"{tree['kind']}_0_{tree['variant']}", x, z, tree["scale"], tree["angle"]]
            self.data["plan"]["trees"].append(row)
        tree["row"] = row

    def lean(self, tree, turn):
        """solve.cpp가 찾은 방향과 기울기."""
        table = self.data["clearance"]["trees"]
        table.append([tree["x"], tree["z"], *turn])
        table.sort(key=lambda r: (r[0], r[1]))

    def clear_stone(self, x, z):
        table = self.data["clearance"]["stones"]
        table[:] = [r for r in table if (f32(r[0]), f32(r[1])) != (f32(x), f32(z))] + [[x, z, 0]]
        table.sort(key=lambda r: (r[0], r[1]))

    def save(self):
        plan, edge = self.data["plan"], self.data["edge"]
        if self.m != "d" and "selected" in plan.get("stats", {}):
            none = sum(r[2] == 0 for r in self.data["clearance"]["stones"])
            count = dict(trees=len(plan["trees"]), herbs=len(edge["herbs"]), outcrops=len(plan["stones"]) - none)
            chosen = plan["stats"]["selected"]
            chosen.pop("young", None)
            chosen.update({k: v for k, v in count.items() if k in chosen and (k != "outcrops" or "fit" in plan["stats"])})
            if "fit" in plan["stats"]:
                plan["stats"]["fit"].update(fitted=len(self.data["clearance"]["trees"]), removed_stones=none)
        for key, path in self.paths.items():
            if self.data[key] != json.loads(self.text[key]):
                path.write_text(json.dumps(self.data[key], separators=(",", ":"), allow_nan=False) + ("\n" if self.text[key].endswith("\n") else ""))
