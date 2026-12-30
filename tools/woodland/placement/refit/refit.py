#!/usr/bin/env python3
"""맵이 바뀐 뒤 영향을 받은 배치만 다시 맞춘다. 나머지 행은 바이트까지 그대로 두고, 옛 원본의 young은 비운다.

  python3 tools/woodland/placement/refit/refit.py --before <아트 원본> --game . --out <새 폴더> [맵...]

--before는 배치를 만들 때의 장부와 맵이 든 프로젝트, --game은 지금 맵이 든 프로젝트다. 두 폴더는 읽기만 하고
작업은 --out 안의 사본에서 한다. 결과는 <out>/game에, 판단 기록은 <out>/<맵>/report.json에 남는다.
"""
import argparse
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

import numpy as np
from scipy.spatial import cKDTree

HERE = Path(__file__).resolve().parent
PLACEMENT = HERE.parent
sys.path[:0] = [str(HERE), str(PLACEMENT), str(PLACEMENT / "runtime")]
from bins import Survey, shape
import watch
from wash import _water, raster
from young import drop_young

WATER, CLIFF, BRINK, KEEP = 1, 32, 64, 128  # land.gd의 표시
ROOTS = ("art", "maps", "src", "fonts")
BUILT = ("grotto", "gwan", "hongye", "jeongja", "pieces", "seokdeung", "seonghwang")  # 건물을 합치기 전 판에는 없다
GRASS = "abcf"  # 풀을 clearance.json으로 비킨 맵. G부터는 실행 중에 비킨다
STAND = 1.5  # 새 비탈에서 밑동을 물리는 거리
BOULDER = .45  # 발에 걸리는 돌의 반지름. 이보다 작은 자갈은 비탈에 남긴다
CHANGED = .25  # 새 비탈로 치는 높이 변화
# 나무를 옮겨 볼 거리와, 그때 받아들이는 수관의 폭과 기울기. 앞의 둘은 방향만 돌리는 자리다. 마지막은 처음 배치의 기준과 같다.
STEPS = ((12., .95, .1), (24., .95, .1), (24., .8, .3))


def f32(v):
    """게임이 읽는 값. 장부의 열쇠는 float32가 정확히 같아야 맞는다."""
    return float(np.float32(v))


def ledgers(m):
    return {"siting": f"art/{m}/siting.json", "clearance": f"art/{m}/clearance.json",
            "edge": f"art/shared/edge/{m}.json", "groves": f"art/shared/groves/{m}.json"}


class Work:
    def __init__(self, out, before, game, maps, binary):
        self.out, self.binary = out, binary
        self.env = dict(os.environ, HOME=str(out / "home"), GODOT_SILENCE_ROOT_WARNING="1")
        for key in ("SJ_BASE_FOREST", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME"):
            self.env.pop(key, None)
        self.old, self.new = out / "before", out / "game"
        for folder, source in ((self.old, before), (self.new, game)):
            folder.mkdir()
            for tree in (*ROOTS, *(t for t in BUILT if (source / t).is_dir())):
                shutil.copytree(source / tree, folder / tree)
            for name in ("project.godot", "main.tscn"):
                shutil.copyfile(source / name, folder / name)
        # 장부는 늘 원본에서 시작한다. 이미 맞춘 프로젝트에서 다시 돌려도 같은 결과가 나온다.
        # 옛 원본의 young은 되살리지 않는다. 두 사본에서 함께 비워야 전후의 나무가 짝이 맞는다.
        self.young = {}
        for m in maps:
            for path in [*ledgers(m).values(), f"art/{m}/contact.res", f"art/{m}/wash.res"]:
                shutil.copyfile(before / path, self.new / path)
            for folder in (self.old, self.new):
                self.young[m] = drop_young(folder, m)
        self.godot(self.old, None)
        self.godot(self.new, None)

    def godot(self, folder, script, *args):
        cmd = ["godot", "--headless", "--path", str(folder)]
        cmd += ["--fixed-fps", "60", "--script", str(script), "--", *map(str, args)] if script else ["--import"]
        done = subprocess.run(cmd, env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=1800)
        if done.returncode or "ERROR:" in done.stdout:
            raise RuntimeError(f"{script or 'import'} {args}\n{done.stdout[-3000:]}")
        return done.stdout

    def solve(self, *args):
        done = subprocess.run([str(self.binary), *map(str, args)], stdout=subprocess.PIPE, text=True, check=True, timeout=1800)
        return done.stdout.splitlines()


class Ground:
    """두 맵의 지면 격자. 새 비탈은 keep.json의 상자 안에서 높이가 바뀐 격자점이다."""

    def __init__(self, old, new, before, after, boxes):
        if before["ground"] != after["ground"]:
            raise ValueError("The map bounds changed. Rebuild the whole map instead")
        x0, z0, cell, nx, nz = after["ground"]
        grids = [np.fromfile(str(p) + ".ground", "<f4").reshape(int(nz), int(nx)) for p in (old, new)]
        self.origin, self.cell, self.grids = np.array([x0, z0]), cell, grids
        change = np.abs(grids[1] - grids[0])
        z, x = np.indices(change.shape) * cell
        x, z = x + x0, z + z0
        inside = np.zeros(change.shape, bool)
        for a, b, c, d in boxes:
            inside |= (x >= a) & (x <= b) & (z >= c) & (z <= d)
        pick = inside & (change >= CHANGED)
        self.slope = cKDTree(np.c_[x[pick], z[pick]]) if pick.any() else None

    def same(self, x, z):
        """이 점을 품은 칸의 네 귀가 두 맵에서 같은가. 풀의 열쇠에는 높이가 들어 있다."""
        i, j = np.floor((np.array([x, z]) - self.origin) / self.cell).astype(int)
        cell = np.s_[j:j + 2, i:i + 2]
        return bool((self.grids[0][cell] == self.grids[1][cell]).all())

    def fresh(self, x, z, reach):
        return self.slope is not None and self.slope.query((x, z))[0] <= reach


class Map:
    def __init__(self, work, m, keep):
        self.work, self.m = work, m
        self.at = work.out / m
        self.at.mkdir()
        self.watch = keep["watch"].get(m, [])
        self.named = keep["sight"].get(m, [])  # 검수에서 가려진 것으로 나온 시선
        self.text = {k: (work.new / p).read_text() for k, p in ledgers(m).items()}
        self.data = {k: json.loads(t) for k, t in self.text.items()}
        self.report = {"map": m, "young_dropped": work.young[m], "moved": [], "refitted": [], "removed_trees": [], "removed_stones": [], "herbs": [], "raised": 0}
        audits = []
        for label, folder in (("before", work.old), ("after", work.new)):
            path = self.at / f"{label}.json"
            work.godot(folder, HERE / "audit.gd", m, path)
            audits.append(json.loads(path.read_text()))
        self.before, self.after = audits
        self.ground = Ground(self.at / "before.json", self.at / "after.json", *audits, keep["slopes"].get(m, []))
        self.sights = self.after["sights"] + self.named
        self.stems = [t for t in self.after["trees"]]
        self.gone = set()  # 비우는 돌의 (x, z)

    # 장부 ------------------------------------------------------------------

    def save(self):
        stats, fit = self.data["siting"]["stats"], self.data["clearance"]
        if "fit" in stats:  # G–I의 수량 기록
            none = sum(r[2] == 0 for r in fit["stones"])
            stats["selected"].pop("young", None)
            stats["selected"].update(trees=len(self.data["siting"]["trees"]),
                                     herbs=len(self.data["edge"]["herbs"]), outcrops=len(self.data["siting"]["stones"]) - none)
            stats["fit"].update(fitted=len(fit["trees"]), removed_stones=none)
        for key, path in ledgers(self.m).items():
            text = json.dumps(self.data[key], separators=(",", ":"), allow_nan=False)
            (self.work.new / path).write_text(text + ("\n" if self.text[key].endswith("\n") else ""))

    def stone(self, x, z, why):
        rows = self.data["clearance"]["stones"]
        rows[:] = [r for r in rows if (f32(r[0]), f32(r[1])) != (f32(x), f32(z))] + [[x, z, 0]]
        rows.sort(key=lambda r: (r[0], r[1]))
        self.gone.add((f32(x), f32(z)))
        self.report["removed_stones"].append([round(x, 2), round(z, 2), why])

    def fitted(self, tree):
        """이 나무에 적힌 기울임 행의 자리. 없으면 None."""
        key = tuple(map(f32, tree["src"]))
        for n, r in enumerate(self.data["clearance"]["trees"]):
            if (f32(r[0]), f32(r[1])) == key:
                return n
        return None

    # 측정 ------------------------------------------------------------------

    def survey(self, label):
        path = self.at / f"{label}.bin"
        log = self.work.godot(self.work.new, HERE / "raw.gd", self.m, path, self.at / "contact.res")
        rows, held = self.work.solve(path), re.search(rf"^HELD {self.m} (\d+) (\d+)$", log, re.M)
        if not rows or not rows[0].startswith("COUNT ") or not held or f"CLEARANCE {self.m} " not in log:
            raise RuntimeError(f"{self.m}: incomplete survey")
        self.report["held"] = [int(n) for n in held.groups()]  # 마지막 조사의 값이 남는다
        return path, rows[0], [r.split() for r in rows[1:]]

    def tree_at(self, x, z):
        found = [t for t in self.stems if math.hypot(t["x"] - x, t["z"] - z) < .002]
        if len(found) != 1:
            raise ValueError(f"{self.m}: no single tree at {x}, {z}")
        return found[0]

    def models(self, survey, tree):
        """한 그루의 세 거리 모델."""
        if not hasattr(survey, "roots"):
            survey.roots = {}
            for r in survey.rows:
                if not r[2]:
                    survey.roots.setdefault((float(r[3][0][0]), float(r[3][0][2])), []).append(r)
        rows = survey.roots.get((f32(tree["x"]), f32(tree["z"])), [])
        if len(rows) != 3:
            raise ValueError(f"{self.m}: missing a distance model {tree}")
        return sorted(rows, key=lambda r: r[0].split("_")[1])

    def hides(self, survey, tree, sight, spot=None):
        """이 나무가, 또는 이 자리로 옮긴 나무가 단서를 가리는 몫. 시점에서 본 거리의 모델로 센다."""
        x, z = (tree["x"], tree["z"]) if spot is None else spot[:2]
        if not watch.crosses(sight, x, z, tree["full"][0] + 1):
            return 0.
        away = math.dist((x, z), (sight["eyes"][0][0], sight["eyes"][0][2]))
        key, mesh, flags, pose, data = self.models(survey, tree)[0 if away < 30 else (1 if away < 46 else 2)]
        if spot is not None:
            c, s = math.cos(tree["angle"]) * tree["scale"], math.sin(tree["angle"]) * tree["scale"]
            pose = np.array([[x, spot[2], z], [c, 0, -s], [0, tree["scale"], 0], [s, 0, c]])
        return watch.hidden([(p, i) for p, i, _ in shape(survey, (key, mesh, flags, pose, data))], sight)

    # 판단 ------------------------------------------------------------------

    def tasks(self, survey):
        """옮길 나무와 까닭. 원본 맵에서도 걸리던 까닭은 그대로 둔다."""
        out = []
        for a, b in zip(self.before["trees"], self.after["trees"]):
            why = sorted(set(b["why"]) - set(a["why"]))
            if self.ground.fresh(b["x"], b["z"], STAND):
                why.append("new-slope")
            if why and b["fixed"]:
                raise ValueError(f"{self.m}: a fixed pine needs a decision {b}")
            if why:
                out.append((b, why))
        self.cams = []
        for spot in self.watch:
            near = watch.cameras(survey, spot["at"], spot["stand"])
            self.cams.append(watch.cameras(survey, spot["at"], spot["clear"]))
            for row in survey.rows:
                if row[2] or row[0].split("_")[1] != "0" or math.dist(row[3][0][[0, 2]], spot["at"]) > 20:
                    continue
                count, gap = watch.inside(near, watch.crown(survey, row), row[3][0])
                tree = self.tree_at(row[3][0][0], row[3][0][2])
                if count and not tree["fixed"]:
                    out.append((tree, [f"camera-inside-crown {count}/{len(near)}"]))
        for sight in self.named:
            for tree in self.stems:
                part = 0. if tree["fixed"] else self.hides(survey, tree, sight)
                if part >= .5:
                    out.append((tree, [f"hides {sight['pair']} {part:.0%}"]))
        # 한 나무에 까닭이 여럿이면 한 번만 옮긴다.
        merged = {}
        for tree, why in out:
            merged.setdefault(id(tree), (tree, []))[1].extend(why)
        return list(merged.values())

    def settle(self, survey, tasks):
        """나무마다 가장 가까운 합격 자리로 옮긴다."""
        left = list(tasks)
        for reach, width, tilt in STEPS:
            if not left:
                break
            jobs = [{"id": n, "key": t["key"], "scale": t["scale"], "angle": t["angle"], "x": t["x"], "z": t["z"],
                     "r": t["full"][0], "h": t["full"][1], "reach": reach} for n, (t, _) in enumerate(left)]
            path = self.at / "jobs.json"
            path.write_text(json.dumps(jobs))
            self.work.godot(self.work.new, HERE / "spots.gd", self.m, path, self.at / "spots.json")
            found = json.loads((self.at / "spots.json").read_text())
            options = [self.screen(survey, t, found[str(n)]) for n, (t, _) in enumerate(left)]
            clean = self.clean(survey, left, options, width, tilt)
            again = []
            for (tree, why), spots in zip(left, clean):
                pick = next((s for s in spots if self.roomy(tree, s)), None)
                if pick is None:
                    again.append((tree, why))
                    continue
                was = [tree["x"], tree["z"]]
                self.place(tree, pick)
                self.report["moved"].append({"key": tree["key"], "from": np.round(was, 2).tolist(),
                                             "to": np.round(pick[:2], 2).tolist(), "distance": round(math.dist(was, pick[:2]), 2), "why": why})
            left = again
        for tree, why in left:
            self.drop(tree, why)

    def screen(self, survey, tree, found):
        """plan.gd가 처음 자리를 고를 때의 규칙. 원본 자리가 이미 어기던 것까지 새로 묻지는 않는다."""
        here = found["here"]
        rocks = [(s["x"], s["z"], s["r"]) for s in self.after["stones"] if (f32(s["x"]), f32(s["z"])) not in self.gone]
        solid = cKDTree([r[:2] for r in rocks])
        points = watch.crown(survey, self.models(survey, tree)[0]) if self.cams else None
        # 옮긴 나무가 다른 단서를 새로 가리지 않는다. Land.bars는 줄기를 세지 않는다.
        most = [.1 if s in self.named else max(.1, self.hides(survey, tree, s)) for s in self.sights]
        out = []
        for s in found["spots"]:
            x, z, y, slope, edge, area, trail, low, shore = s[:9]
            if edge < min(1.6, here[4]) or area & (WATER | CLIFF | BRINK | KEEP) or slope >= max(.7, here[3]):
                continue
            if trail > max(.23, here[6]) or low > max(.5, here[7]) or self.ground.fresh(x, z, STAND + 1):
                continue
            if not self.roomy(tree, s):
                continue
            if any(math.dist((x, z), rocks[k][:2]) < rocks[k][2] + 1.1 * tree["scale"] for k in solid.query_ball_point((x, z), 4)):
                continue
            if points is not None and any(watch.inside(c, points, np.array([x, y, z]))[0] for c in self.cams):
                continue
            if any(self.hides(survey, tree, sight, s) > limit for sight, limit in zip(self.sights, most)):
                continue
            out.append(s)
            if len(out) == 80:
                break
        return out

    def clean(self, survey, tasks, options, width, tilt):
        """실제 세 거리 모델을 후보마다 세워 지면과 바위에 대 본다. 바위에 닿지 않고 이만큼만 고치면 되는 자리를 남긴다."""
        rows = [r for r in survey.rows if r[2]]
        fixed = len(rows)
        for (tree, _), spots in zip(tasks, options):
            models = self.models(survey, tree)
            c, s = math.cos(tree["angle"]) * tree["scale"], math.sin(tree["angle"]) * tree["scale"]
            for spot in spots:
                pose = [[spot[0], spot[2], spot[1]], [c, 0, -s], [0, tree["scale"], 0], [s, 0, c]]
                for key, mesh, flags, _, data in models:
                    root = [spot[9], spot[10], 1] if data[2] > .5 else [0, 0, 0]
                    rows.append((key, mesh, flags, pose, [*root, data[3]]))
        if len(rows) == fixed:
            return options
        path = self.at / "spots.bin"
        survey.write(path, rows)
        bad, last = set(), None
        for r in map(str.split, self.work.solve(path)[1:]):
            if r[0] == "TREE":
                last = f32(r[1]), f32(r[2])
                c, s, u, v = map(float, r[6:10])
            if r[0] == "STONE" or r[5] != "1" or math.hypot(c, s) < width or math.hypot(u, v) > tilt:
                bad.add(last)
        path.unlink()
        return [[s for s in spots if (f32(s[0]), f32(s[1])) not in bad] for spots in options]

    def roomy(self, tree, spot):
        """줄기 사이의 간격. A–F는 fit/spacing.py, G–I는 summer/fit.py와 같다."""
        for other in self.stems:
            if other is tree:
                continue
            gap = math.dist(spot[:2], (other["x"], other["z"]))
            same = (other["key"].split("_")[0], other["key"][-1]) == (tree["key"].split("_")[0], tree["key"][-1])
            if self.m >= "g":
                least = 9.0 if same else 2.8
            elif min(other["full"][1], tree["full"][1]) < 4:
                least = 1.78
            else:
                least = 5.4 if same else 2.45
            if gap < least:
                return False
        return True

    def place(self, tree, spot):
        rows, dest = self.data["groves"], [f32(spot[0]), f32(spot[2]), f32(spot[1])]
        for r in rows:
            if math.hypot(r[2] - tree["x"], r[4] - tree["z"]) < .002:
                r[2:] = dest
                break
        else:
            rows.append([*tree["src"], *dest])
        n = self.fitted(tree)
        if n is not None:
            del self.data["clearance"]["trees"][n]
        tree.update(x=dest[0], y=dest[1], z=dest[2], ground=None)

    def drop(self, tree, why):
        """둘 자리가 없는 장식 나무는 뺀다."""
        rows = self.data["siting"]["trees"]
        key = tuple(map(f32, tree["src"]))
        rows[:] = [r for r in rows if tuple(map(f32, r[1:3])) != key]
        self.data["groves"][:] = [r for r in self.data["groves"] if math.hypot(r[2] - tree["x"], r[4] - tree["z"]) >= .002]
        n = self.fitted(tree)
        if n is not None:
            del self.data["clearance"]["trees"][n]
        self.stems.remove(tree)
        self.report["removed_trees"].append([tree["key"], round(tree["x"], 2), round(tree["z"], 2), why])

    def stones(self):
        for a, b in zip(self.before["stones"], self.after["stones"]):
            why = sorted(set(b["why"]) - set(a["why"]))
            if b["r"] >= BOULDER and self.ground.fresh(b["x"], b["z"], b["r"]):
                why.append("new-slope")
            if why:
                self.stone(*b["src"], ",".join(why))

    def herbs(self):
        """새로 막힌 포기는 빼고, 지면이 달라진 포기는 묻힌 깊이를 지켜 올리고 내린다."""
        rows, out = self.data["edge"]["herbs"], []
        for a, b, row in zip(self.before["herbs"], self.after["herbs"], rows):
            why = sorted(set(b["why"]) - set(a["why"]))
            if why:
                self.report["herbs"].append([b["key"], round(b["x"], 2), round(b["z"], 2), ",".join(why)])
                continue
            if abs(b["ground"] - a["ground"]) > .002:
                row = [*row[:2], f32(row[2] + b["ground"] - a["ground"]), *row[3:]]
                self.report["raised"] += 1
            out.append(row)
        self.data["edge"]["herbs"] = out

    def seat(self):
        """이식표의 Y는 절대 높이다. 자리는 그대로인데 지면이 달라진 나무를 다시 앉힌다."""
        for a, b in zip(self.before["trees"], self.after["trees"]):
            if b["moved"] and b["ground"] is not None and abs(b["ground"] - a["ground"]) > .002:
                for r in self.data["groves"]:
                    if math.hypot(r[2] - b["x"], r[4] - b["z"]) < .002:
                        r[3] = f32(r[3] + b["ground"] - a["ground"])
                        self.report["raised"] += 1

    def refine(self, rows):
        """남는 나무는 검사기의 방향과 기울기를 받아 적는다. 80%보다 좁아지면 옮긴다."""
        move, tree = [], None
        for r in rows:
            if r[0] == "STONE":
                if tree is not None:
                    self.stone(float(r[1]), float(r[2]), "tree")
                continue
            tree = self.tree_at(float(r[1]), float(r[2]))
            if tree["fixed"]:
                raise ValueError(f"{self.m}: a fixed pine needs a decision {tree}")
            c, s, u, v = map(float, r[6:10])
            table, n = self.data["clearance"]["trees"], self.fitted(tree)
            a, b, j, k = table[n][2:] if n is not None else (1, 0, 0, 0)
            turn = [c * a - s * b, s * a + c * b, c * j - s * k + u, s * j + c * k + v]
            if r[5] != "1" or math.hypot(*turn[:2]) < .8:
                move.append((tree, ["collides"]))
                tree = None
                continue
            row = [*tree["src"], *turn]
            if n is None:
                table.append(row)
                table.sort(key=lambda q: (q[0], q[1]))
            else:
                table[n] = row
            self.report["refitted"].append([tree["key"], round(tree["x"], 2), round(tree["z"], 2)])
        return move

    def trees(self):
        self.stones()
        self.herbs()
        self.seat()
        self.save()
        path, count, rows = self.survey("now")
        self.report["count_before"] = count
        survey = Survey(path)
        tasks = self.tasks(survey)
        busy = {id(t) for t, _ in tasks}
        # 어차피 옮길 나무에 딸린 충돌은 볼 것이 없다.
        kept, tree = [], None
        for r in rows:
            if r[0] == "TREE":
                tree = self.tree_at(float(r[1]), float(r[2]))
            if id(tree) not in busy:
                kept.append(r)
        tasks += self.refine(kept)
        self.settle(survey, tasks)
        path.unlink()
        for turn in range(5):
            self.save()
            path, count, rows = self.survey("final")
            if not rows:
                break
            survey = Survey(path)
            self.settle(survey, self.refine(rows))
        else:
            raise RuntimeError(f"{self.m}: contacts remain {rows[:4]}")
        self.report["count"] = count
        return path

    # 풀 --------------------------------------------------------------------

    def grass(self, folder, trees, label):
        """풀과 낮은 꽃을 모두 펼쳐 지면, 바위, 뿌리와 대조한다. 뿌리 자리마다 검사기의 제안을 준다."""
        path = self.at / f"{label}.meadow"
        log = self.work.godot(folder, PLACEMENT / "runtime/meadow.gd", self.m, path)
        if f"MEADOW {self.m} " not in log or f"FLORA {self.m} " not in log:
            raise RuntimeError(f"{self.m}: incomplete meadow")
        out = {}
        for line in self.work.solve(trees, path)[1:]:
            _, _, _, *values = line.split()
            out["meadow", *map(float, values[:3])] = list(map(float, values))
        for line in self.work.solve(trees, "--flora", f"{path}.flora", self.m):
            if line.split()[0] in ("COUNT", "GROUP"):
                continue
            _, kind, _, *values = line.split()
            out[kind, *map(float, values[:3])] = list(map(float, values))
        path.unlink()
        Path(f"{path}.flora").unlink()
        return out

    def meadow(self, trees):
        """맵이 바뀌어 새로 닿는 포기만 비킨다. 원본 맵에서도 나오던 제안은 건드리지 않는다."""
        old = self.at / "before.bin"
        self.work.godot(self.work.old, HERE / "raw.gd", self.m, old, "-")
        known = self.grass(self.work.old, old, "before")
        old.unlink()
        plan = self.data["clearance"]
        tables = {"meadow": plan["meadow"], **plan["flora"]}
        stale = 0
        for rows in tables.values():
            keep = [r for r in rows if self.ground.same(r[0], r[2])]
            stale += len(rows) - len(keep)
            rows[:] = keep
        edits = {"stale": stale, "known": len(known), "moved": 0, "removed": 0}
        for turn in range(5):
            self.save()
            fresh = {k: v for k, v in self.grass(self.work.new, trees, "after").items() if k not in known}
            if not fresh:
                break
            for (kind, *point), row in sorted(fresh.items()):
                rows = tables.setdefault(kind, [])
                spot = tuple(map(f32, point))
                # 이미 한 번 비킨 포기면 원래 뿌리의 행을 고친다.
                mine = next((r for r in rows if len(r) > 3 and tuple(map(f32, r[3:6])) == spot), None)
                if mine:
                    mine[3:] = row[3:]
                else:
                    rows.append(row)
                    rows.sort()
                edits["moved" if len(row) > 3 else "removed"] += 1
            for kind, rows in tables.items():
                if kind != "meadow":
                    plan["flora"][kind] = rows
        else:
            raise RuntimeError(f"{self.m}: grass contacts remain {list(fresh.items())[:3]}")
        self.report["grass"] = edits

    # 음영 ------------------------------------------------------------------

    def light(self):
        """접지 음영은 survey.gd가 함께 굽는다. 수관, 물가, 햇빛, 뿌리는 새 지형과 실제 물가에서 다시 굽는다."""
        samples = self.at / "contact.res.samples"
        out = raster(self.m, samples)
        banks = np.array(self.after["banks"], np.float32)
        if len(banks):
            out[:, :, 1] = _water(out.shape[:2], banks, np.fromfile(samples, "<f4", count=2)) * 255
        h, w, _ = out.shape
        out.tofile(self.at / "wash.rgba")
        self.work.godot(self.work.new, PLACEMENT / "runtime/wash.gd", self.at / "wash.rgba", w, h, self.at / "wash.res")
        for name in ("contact.res", "wash.res"):
            shutil.copyfile(self.at / name, self.work.new / "art" / self.m / name)
        for name in ("wash.rgba", "contact.res.samples"):
            (self.at / name).unlink()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--before", type=Path, required=True, help="배치를 만들 때의 아트와 맵")
    parser.add_argument("--game", type=Path, required=True, help="지금의 프로젝트")
    parser.add_argument("--out", type=Path, required=True, help="두 프로젝트 밖의 새 폴더")
    parser.add_argument("--compare", action="store_true", help="결과가 --game에 든 자료와 같은지 본다")
    parser.add_argument("maps", nargs="*", metavar="맵", help="a b c f g h i. 적지 않으면 모두")
    args = parser.parse_args()
    maps = list(dict.fromkeys(args.maps)) or list("abcfghi")
    if not set(maps) <= set("abcfghi"):
        parser.error("Maps are a b c f g h i")
    before, game, out = args.before.resolve(strict=True), args.game.resolve(strict=True), args.out.resolve()
    if out.exists() or out.is_relative_to(before) or out.is_relative_to(game):
        parser.error("--out must be a new folder outside both projects")
    out.mkdir(parents=True)
    binary = out / "solve"
    subprocess.run([os.environ.get("CXX", "g++"), "-std=c++17", "-O3", "-ffp-contract=off",
                    str(PLACEMENT / "solver/solve.cpp"), "-o", str(binary)], check=True)
    work = Work(out, before, game, maps, binary)
    keep = json.loads((HERE / "keep.json").read_text())
    different = []
    for m in maps:
        job = Map(work, m, keep)
        trees = job.trees()
        if m in GRASS:
            job.meadow(trees)
        trees.unlink()
        job.light()
        (job.at / "report.json").write_text(json.dumps(job.report, ensure_ascii=False, indent=1) + "\n")
        print(m, job.report["count"], "비운 축소 성목", job.report["young_dropped"], "옮김", len(job.report["moved"]), "뺀 나무", len(job.report["removed_trees"]),
              "기울임", len(job.report["refitted"]), "뺀 돌", len(job.report["removed_stones"]), "뺀 포기", len(job.report["herbs"]),
              "다시 앉힘", job.report["raised"], "게임이 숨기는 나무와 돌", *job.report["held"], "풀", job.report.get("grass", {}), flush=True)
        for path in [*ledgers(m).values(), f"art/{m}/contact.res", f"art/{m}/wash.res"]:
            if args.compare and (work.new / path).read_bytes() != (game / path).read_bytes():
                different.append(path)
    if different:
        raise SystemExit("Different: " + ", ".join(different))


if __name__ == "__main__":
    main()
