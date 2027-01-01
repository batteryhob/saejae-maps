#!/usr/bin/env python3
"""A~O에 실제로 서는 풀, 꽃, 억새, 관목을 한 포기씩 센다. 프로젝트는 읽기만 하고 사본에서 돌린다.

python3 -B tools/woodland/audit/census.py --out <프로젝트 밖 폴더>            이 프로젝트의 열다섯 맵
  --game <폴더>      다른 판을 센다. 시설이 들어간 판은 pieces와 해당 건축물 폴더도 함께 둔다
  --maps jkl         고른 맵만 센다
  --before <파일>    이전 census.json과 견준다
  --keep             Godot이 적은 원자료(맵마다 5~40 MB)를 <out>/raw에 남긴다

godot 4.7.2, xvfb-run, numpy, scipy가 있어야 한다. Godot은 한 번에 하나만 띄운다.
끝나는 값: 0 이상 없음, 1 사람이 볼 것이 있음, 2 세지 못함. 뜻과 한계는 docs/nature/census.md에 있다.
"""
import argparse
import csv
import filecmp
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

import numpy as np
from scipy.ndimage import label, map_coordinates
from scipy.spatial import cKDTree

HERE = Path(__file__).resolve().parent
SCRIPT = Path("tools/woodland/audit/census.gd")
sys.path.insert(0, str(HERE.parents[2] / ".agents/skills/saejae-level-review/scripts"))
from runtime_files import RUNTIME, game_files, extracted_texture
MAPS = "abcdefghijklmno"

# 갈래마다의 종. catalog 이름의 첫 마디이고, shrub_로 시작하면 둘째 마디다. 새 종을 심으면 여기에 한 낱말을 더한다
KINDS = {
    "풀": "grass",
    "꽃": "flower yellow daylily",
    "억새": "silver",
    "관목": "azalea rhodo berry ssari guksu saenggang hwasal hoeyang beodeul jjille cheoljjuk tan",
    "양치": "fern rockfern hosta clubmat",
    "갈대": "reed",
}
# 세지 않는 것. 다만 D의 폭포 밑(CliffFoot)에 떨기 대신 박아 둔 나무는 '성목 축소'로 센다
KIND = {name: kind for kind, names in {
    **KINDS,
    "나무": "birch cherry gold hornbeam maple oak pine willow zelkova snag trunk stump log",
    "돌": "bedrock gravel shard slab stream talus tor",
}.items() for name in names.split()}
# 갈래마다 있어야 하는 맵과, 나머지 맵에서 0인 까닭. 근거는 docs/nature/census.md에 있다
PLAN = {
    "풀": (MAPS, ""),
    "꽃": ("defghijkl", "늦겨울과 겨울"),
    "억새": ("abcjklmno", "봄과 여름"),
    "관목": (MAPS, ""),
    "양치": ("defghijkl", "늦겨울과 겨울"),
    "갈대": ("d", "D의 물가에만 심는 종"),
}
SOUGHT = ("풀", "꽃", "억새", "관목")  # 없는 칸의 좌표를 적는 갈래. 양치와 갈대는 그늘과 물가를 가려 심는다
# 식생 표가 없어도 되는 MultiMesh. 발밑 먹 그늘은 납작하고, 꽃잎은 셰이더로, 여우가 숨는 풀숲은 자리로 가른다
FLAT = 0.05
PETALS = ("petals.gdshader", "drift.gdshader")
PROPS = "Props/"

NEAR, FAR, SCENE = 0, 1, 2  # census.gd의 출처
BARS = "맵 밖|벽과 50도 넘는 비탈|길|물|전투터|물건 곁|지물|벼랑 끝".split("|")  # census.gd의 BARS 차례
PATH, HELD, TROD, WALK = 1 << 2, 1 << 12, 1 << 13, 1 << 14
STEEP = {"d": 50.0}  # 심기 코드가 풀을 세우는 가장 가파른 비탈. 다른 맵은 39도(기울기 .81)
LANDS = ["길섶", "숲 바닥", "바위턱", "돌 밑", "가파른 비탈", "아트가 비운 자리", "길 가운데", *BARS[1:2], *BARS[3:]]
SOWN = LANDS[:2]  # 걸어서 닿고 심어도 되는 땅. 밀도와 빈자리는 여기서 잰다
TILE, CELL, BLOCK = 10, 2.0, 20
AREA = CELL ** 2
BARE = 1.0  # 가장 가까운 포기가 이보다 멀면 빈자리
GAPS = ["맵", "무엇", "x", "y", "z", "넓이 ㎡", "포기/㎡", "가까운 포기까지 m", "길", "길 가장자리에서 m", "땅"]


# 사본과 Godot ---------------------------------------------------------------------

def refresh(game, copy):
    """사본을 원본에 맞추고, 다시 가져와야 하는지와 센 판의 지문을 준다. 이미 가져온 자산의 .godot은 그대로 쓴다."""
    source = {name: game / name for name in game_files(game)}
    source[SCRIPT] = HERE / SCRIPT.name

    changed, total = not (copy / ".godot").exists(), hashlib.sha256()
    for old in [p for top in (*RUNTIME, "tools") for p in (copy / top).rglob("*") if p.is_file()]:
        name = old.relative_to(copy)
        if name not in source and name.suffix not in (".uid", ".import") and not extracted_texture(old):
            old.unlink()
            changed = True
    for name, path in sorted(source.items()):
        goal = copy / name
        if not goal.exists() or not filecmp.cmp(path, goal, shallow=False):
            goal.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, goal)
            changed = True
        if name != SCRIPT:
            total.update(f"{name}\0".encode() + hashlib.sha256(goal.read_bytes()).digest())
    return changed, total.hexdigest()[:16]


def godot(out, log, *args, limit=1200):
    """사용자의 저장과 떨어진 곳에서 Godot 하나를 돌린다. 기록에 오류가 있으면 끝나는 값이 0이어도 실패다."""
    home = out / "home"
    env = dict(os.environ, HOME=str(home), GODOT_SILENCE_ROOT_WARNING="1",
               **{f"XDG_{kind}_HOME": str(home / kind.lower()) for kind in ("DATA", "CONFIG", "CACHE")})
    home.mkdir(parents=True, exist_ok=True)
    log.parent.mkdir(parents=True, exist_ok=True)
    with log.open("w") as stream:
        try:
            code = subprocess.run([*map(str, args)], stdout=stream, stderr=subprocess.STDOUT, env=env, timeout=limit).returncode
        except subprocess.TimeoutExpired:
            code = f"{limit}초 초과"
    bad = [row for row in log.read_text(errors="replace").splitlines() if "ERROR" in row]
    if code or bad:
        raise RuntimeError(f"Godot 실패({code}): {bad[0] if bad else ''} 기록은 {log}")


def collect(out, m):
    for old in (out / "raw").glob(f"{m}.*"):
        old.unlink()
    godot(out, out / "log" / f"{m}.log", "xvfb-run", "-a", "godot", "--path", out / "game", "--rendering-method", "gl_compatibility",
          "--audio-driver", "Dummy", "--resolution", "320x180", "--disable-render-loop", "--fixed-fps", "60",
          "--script", SCRIPT, "--", m, out / "raw")


# 포기 -----------------------------------------------------------------------------

def read(raw, m):
    """적어 온 노드를 포기의 표 하나로 편다."""
    meta = json.loads((raw / f"{m}.json").read_text())
    word = np.memmap(raw / f"{m}.rows", "<i4", "r")
    names, table, at = [], [], 0
    while at < len(word):
        mesh, source, x, z, count, stride = (int(v) for v in word[at:at + 6])
        pose = word[at + 6:at + 18].view("<f4").reshape(4, 3)
        body = word[at + 18:at + 18 + count * stride].view("<f4").reshape(count, stride)
        at += 18 + count * stride
        mesh = meta["meshes"][mesh]
        name = mesh["key"].removeprefix("shrub_").split("_")[0]
        if name not in names:
            names.append(name)
        size = np.linalg.norm(body[:, [1, 5, 9]] @ pose[:3], axis=1)
        part = np.empty(count, [("name", "<i4"), ("at", "<f4", 3), ("tall", "<f4"), ("half", "<f4"), ("leaf", "<f4"), ("source", "<i4"), ("x", "<i4"), ("z", "<i4")])
        part["name"], part["at"] = names.index(name), body[:, [3, 7, 11]] @ pose[:3] + pose[3]
        part["tall"], part["half"], part["leaf"] = size * mesh["tall"], size * mesh["wide"] / 2, size ** 2 * mesh["area"]
        part["source"], part["x"], part["z"] = source, x, z
        table.append(part)
    return meta, np.array(names), np.concatenate(table)


def individuals(meta, names, table):
    """여러 번 적힌 포기를 하나로 모은다. 그물의 거리 단계가 달라도 종과 밑동이 같으면 한 포기다. 장식 돌은 따로 준다."""
    table = table[np.argsort(table["source"], kind="stable")]  # 타일에 선 것을 먼저 남긴다
    root = np.empty(len(table), [("name", "<i4"), ("at", "<f4", 3)])
    root["name"], root["at"] = table["name"], table["at"]
    _, first, one = np.unique(root.view("V16"), return_index=True, return_inverse=True)
    source, kind = table["source"], np.array([KIND.get(name, "미분류") for name in names])[table["name"]]
    herb = ~np.isin(kind, ["돌", "나무"])
    seen = lambda pick: np.unique(one[pick & herb])
    near, far, scene, walk = seen(source == NEAR), seen(source == FAR), seen(source == SCENE), seen(source > SCENE)
    ring, fixed = np.setdiff1d(far, near), np.setdiff1d(scene, np.union1d(near, far))
    lost = np.setdiff1d(walk, np.concatenate([near, ring, fixed]))
    foot = np.isin(table["x"], [n for n, place in enumerate(meta["places"]) if "CliffFoot" in place])
    small = np.unique(one[(kind == "나무") & (source == SCENE) & foot])
    inner = {tuple(tile) for tile in meta["tiles"]}
    twice = {
        "ring": len(far) - len(ring),  # 바깥 고리에 다시 서는 같은 포기. 세지 않는다
        "same": int((herb & (source == NEAR)).sum()) - len(near),
        "pops": sum((int(table["x"][n]), int(table["z"][n])) in inner for n in first[ring]),
        "unseen": len(lost),
    }
    visits = {beat[0]: len(seen(source == SCENE + 1 + n)) for n, beat in enumerate(meta["visits"])}
    plant = table[first[np.concatenate([near, ring, fixed, lost, small])]]
    where = np.array([meta["places"][x] if s >= SCENE else ("타일", "바깥 고리")[s] for s, x in zip(plant["source"], plant["x"])])
    return plant, where, twice, visits, table[first[np.unique(one[kind == "돌"])]]


# 땅 -------------------------------------------------------------------------------

class Ground:
    """타일을 나눈 2 m 칸. at 한가운데, kind 땅의 갈래, road와 gap은 가장 가까운 길과 그 가장자리까지의 거리."""

    def __init__(self, raw, m, meta, stone):
        x0, z0, self.step, wide, _ = meta["grid"]
        self.origin = np.array([x0, z0])
        self.high = np.fromfile(raw / f"{m}.heights", "<f4").reshape(-1, int(wide))
        cell = np.fromfile(raw / f"{m}.land", [("bits", "<i4"), ("slope", "<f4"), ("road", "<i4"), ("gap", "<f4")])
        self.road, self.gap = np.array(meta["roads"])[cell["road"]], cell["gap"]
        self.tiles = np.array(meta["tiles"])
        inner = np.stack(np.meshgrid(np.arange(5), np.arange(5)), -1).reshape(-1, 2) * CELL + CELL / 2
        self.at = (self.tiles[:, None] * TILE + inner[None]).reshape(-1, 2)
        bits = cell["bits"]
        rules = [(BARS[n], bits & 1 << n) for n in range(len(BARS)) if 1 << n != PATH]  # 앞에 적힌 까닭이 이긴다
        rules += [("길 가운데", bits & TROD), ("아트가 비운 자리", bits & HELD), ("가파른 비탈", cell["slope"] > STEEP.get(m, 39.0)), ("길섶", bits & PATH), ("바위턱", ~bits & WALK)]
        self.kind = np.select([test != 0 for _, test in rules], [name for name, _ in rules], "숲 바닥")
        stone = stone[stone["half"] < 3]  # 폭포를 따라 길게 깎은 바위는 원으로 볼 수 없다
        under = np.unique(np.concatenate([*cKDTree(self.at).query_ball_point(stone["at"][:, [0, 2]], stone["half"]), []]).astype(int))
        self.kind[under[np.isin(self.kind[under], LANDS[:3])]] = "돌 밑"
        self.sown = np.isin(self.kind, SOWN)
        self.corner = self.tiles.min(0)
        self.index = np.full(self.tiles.max(0) - self.corner + 1, -1)
        self.index[tuple((self.tiles - self.corner).T)] = np.arange(len(self.tiles))

    def height(self, p):
        return map_coordinates(self.high, ((p - self.origin) / self.step).T[::-1], order=1, mode="nearest")

    def find(self, p):
        """포기가 선 칸의 번호. 땅을 적지 않은 타일이면 -1이다."""
        tile = np.floor(p / TILE).astype(int)
        inside = ((tile >= self.corner) & (tile <= self.tiles.max(0))).all(1)
        row = np.full(len(p), -1)
        row[inside] = self.index[tuple((tile[inside] - self.corner).T)]
        spot = np.floor((p - tile * TILE) / CELL).astype(int).clip(0, 4)
        return np.where(row < 0, -1, row * 25 + spot[:, 1] * 5 + spot[:, 0])

    def row(self, m, what, n, m2, density="", gap=""):
        """gaps.csv의 한 줄. n은 짚어 보일 칸이다."""
        x, z = self.at[n]
        return [m, what, float(x), round(float(self.height(self.at[[n]])[0]), 1), float(z), int(m2), density, gap,
                str(self.road[n]), round(float(self.gap[n]), 1) if self.road[n] else "", str(self.kind[n])]

    def middle(self, cells):
        """칸 무리의 한가운데에 가장 가까운 칸."""
        return cells[np.argmin(((self.at[cells] - self.at[cells].mean(0)) ** 2).sum(1))]


def patches(at, gap):
    """맞닿은 빈 칸을 한 덩이로 묶는다. 넓은 것부터 [가장 외진 칸, 넓이]를 준다."""
    if not len(at):
        return []
    spot = np.floor(at / CELL).astype(int)
    spot -= spot.min(0)
    sheet = np.zeros(spot.max(0) + 1, bool)
    sheet[tuple(spot.T)] = True
    group = label(sheet, np.ones((3, 3)))[0][tuple(spot.T)]
    out = []
    for n in range(1, group.max() + 1):
        mine = np.flatnonzero(group == n)
        out.append((mine[np.argmax(gap[mine])], len(mine) * AREA))
    return sorted(out, key=lambda row: (-row[1], row[0]))


# 재기 -----------------------------------------------------------------------------

def measure(raw, m):
    meta, names, table = read(raw, m)
    plant, where, twice, visits, stone = individuals(meta, names, table)
    land = Ground(raw, m, meta, stone)
    name = names[plant["name"]]
    kind = np.array(["성목 축소" if KIND.get(n) == "나무" else KIND.get(n, "미분류") for n in names])[plant["name"]]
    flat = plant["at"][:, [0, 2]]
    low = np.abs(plant["at"][:, 1] - land.height(flat)) < 2.0  # 벽 위에 박아 둔 포기는 땅의 밀도에 넣지 않는다
    spot = np.where(low, land.find(flat), -1)
    count = lambda pick=slice(None): np.bincount(spot[pick][spot[pick] >= 0], minlength=len(land.at))
    every, sown = count(), land.sown
    rate = lambda pick: round(float(every[pick].sum() / (pick.sum() * AREA)), 2)
    gaps = []

    # 빈자리와 덮은 땅
    near_by, which = cKDTree(flat[low]).query(land.at, k=12)
    gap, cover = near_by[:, 0], (near_by < plant["half"][low][which]).any(1)
    bare = np.flatnonzero(sown & (gap > BARE))
    holes = patches(land.at[bare], gap[bare])
    gaps += [land.row(m, "빈자리", bare[n], size, 0, round(float(gap[bare[n]]), 1)) for n, size in holes]

    # 10 m 타일마다의 밀도. 심을 땅이 20 ㎡에 못 미치는 타일은 보지 않는다
    tile = np.arange(len(land.at)) // 25
    room = np.bincount(tile, sown) * AREA
    wide = np.flatnonzero(room >= 20)
    dense = np.bincount(tile, every * sown)[wide] / room[wide]
    thin = dense < np.median(dense) / 2
    for t, d in sorted(zip(wide[thin], dense[thin]), key=lambda row: row[1]):
        n = land.middle(np.flatnonzero(sown & (tile == t)))
        gaps.append(land.row(m, "성긴 타일", n, room[t], round(float(d), 2), round(float(gap[n]), 1)))

    # 20 m 칸마다 갈래가 서 있는가. 심을 땅이 40 ㎡에 못 미치는 칸은 보지 않는다
    block = np.unique(np.floor(land.at / BLOCK).astype(int), axis=0, return_inverse=True)[1].reshape(-1)
    space = np.bincount(block, sown) * AREA
    big = space >= 40
    kinds = {}
    for each in dict.fromkeys([*KINDS, *kind]):
        pick = kind == each
        there = np.bincount(block, count(pick) * sown)
        kinds[each] = {
            "count": int(pick.sum()), "species": {str(s): int((name[pick] == s).sum()) for s in np.unique(name[pick])},
            "tall": round(float(np.median(plant["tall"][pick])), 2) if pick.any() else 0,
            "per_100m2": round(float(there.sum() / space.sum() * 100), 1), "blocks": int((there[big] > 0).sum()),
            # 심을 땅의 넓이대로 고르게 퍼지면 0, 한곳에 몰리면 1
            "skew": round(float(np.abs(there / there.sum() - space / space.sum()).sum() / 2), 2) if there.any() else None,
        }
        if each in SOUGHT and m in PLAN[each][0]:
            gaps += [land.row(m, f"{each} 없음", land.middle(np.flatnonzero(sown & (block == b))), space[b]) for b in np.flatnonzero(big & (there == 0))]

    # 길마다. 길섶과 길에서 12 m 안의 숲 바닥이다
    beside = sown & (land.road != "")
    roads = {}
    for road in np.unique(land.road[beside]):
        pick = beside & (land.road == road)
        roads[str(road)] = {"m2": int(pick.sum() * AREA), "per_m2": rate(pick),
                            **{each: int(count(kind == each)[pick].sum()) for each in kinds if kinds[each]["count"]}}

    order = np.lexsort((*plant["at"].T, name))
    mark = hashlib.sha256(name[order].astype("S12").tobytes() + plant["at"][order].tobytes() + plant["tall"][order].tobytes())
    result = {
        "title": meta["title"], "season": meta["season"], "print": mark.hexdigest()[:16], "count": len(plant), "kinds": kinds,
        "where": {str(w): int((where == w).sum()) for w in np.unique(where)}, "twice": twice, "visits": visits,
        "land": {each: {"m2": int((land.kind == each).sum() * AREA), "plants": int(every[land.kind == each].sum())} for each in LANDS if (land.kind == each).any()},
        "sown": {
            "m2": int(sown.sum() * AREA), "plants": int(every[sown].sum()), "per_m2": rate(sown), "cover": round(float(cover[sown].mean()), 3),
            "leaf_per_m2": round(float(np.bincount(spot[spot >= 0], plant["leaf"][spot >= 0], len(land.at))[sown].sum() / (sown.sum() * AREA)), 2),
            **{f"p{n}": round(float(np.percentile(dense, n)), 2) for n in (10, 50, 90)}, "cv": round(float(dense.std() / dense.mean()), 2),
            "tiles": len(wide), "thin": int(thin.sum()), "blocks": int(big.sum()),
        },
        "bare": {"m2": int(len(bare) * AREA), "share": round(len(bare) / int(sown.sum()), 4), "patches": len(holes), "widest": round(float(gap[sown].max()), 1),
                 "ledge_m2": int(((land.kind == "바위턱") & (gap > BARE)).sum() * AREA)},
        "roads": roads, "others": meta["others"],
    }
    return result, gaps, {"name": name, "kind": kind, "at": plant["at"], "tall": plant["tall"], "where": where}, meta


def planned(game, m, meta, plants):
    """배치표의 보충 포기 가운데 갈 수 있는 타일에 든 것이 모두 섰는가. 서지 않은 행을 준다."""
    path = game / "art/shared/edge" / f"{m}.json"
    herbs = json.loads(path.read_text())["herbs"]
    tiles = {tuple(tile) for tile in meta["tiles"]}
    changes = {int(i): change for i, change in meta["edge_changes"].items()}
    report = dict(all=len(herbs), due=0, burn=0, clearance=0, footprint=0, moved=0, owners={}, gone=0, unexpected=0)
    due = {}
    for i, (key, x, y, z, *_) in enumerate(herbs):
        if (x // TILE, z // TILE) not in tiles:
            continue
        change = changes.pop(i, {})
        reason = change.get("reason")
        if reason:
            if reason not in ("burn", "clearance", "footprint", "moved"):
                raise ValueError(f"{m} edge[{i}]: unknown filter {reason}")
            report[reason] += 1
            if reason == "footprint":
                owner = change["owner"]
                report["owners"][owner] = report["owners"].get(owner, 0) + 1
        report["due"] += 1
        target = change["target"] if reason == "moved" else [x, y, z]
        due.setdefault(key.split("_")[0], []).append((target, reason in (None, "moved")))
    if changes:
        raise ValueError(f"{m}: filtered rows outside surveyed tiles: {sorted(changes)}")
    gaps = []
    for each, mine in sorted(due.items()):
        there = plants["at"][plants["name"] == each]
        # omit.py와 같은 3차원 1 cm 기준. 같은 XZ의 다른 층이나 이웃 포기로 대신하지 않는다.
        distance = cKDTree(there).query([at for at, _ in mine])[0]
        for (at, expected), d in zip(mine, distance):
            if (d < 0.01) == expected:
                continue
            report["gone" if expected else "unexpected"] += 1
            gaps.append([m, "표에만 있음" if expected else "솎은 자리에 섬", *(round(v, 1) for v in at), "", "", "", "", "", each])
    return report, gaps


# 보고 -----------------------------------------------------------------------------

def doubts(maps):
    """사람이 볼 것. 밀도가 낮다거나 원화와 다르다는 판정은 하지 않는다."""
    out = []
    for m, r in maps.items():
        kinds = r["kinds"]
        out += [f"{m} {kind} 0포기: 0이어야 할 까닭을 적은 곳이 없다" for kind, (where, _) in PLAN.items() if m in where and not kinds[kind]["count"]]
        if "미분류" in kinds:
            out.append(f"{m} 표에 없는 종 {kinds['미분류']['species']}: census.py의 KINDS에 넣는다")
        if "성목 축소" in kinds:
            out.append(f"{m} 성목을 줄여 떨기로 쓴 것 {kinds['성목 축소']['count']}그루 {kinds['성목 축소']['species']}")
        for key, what in (("same", "같은 자리에 겹쳐 심은 포기"), ("pops", "바깥 고리에만 있어 다가가면 사라지는 포기"),
                          ("unseen", "걸어가면 서는데 타일에도 붙박이에도 없는 포기. 이 도구가 다 세지 못한다")):
            out += [f"{m} {what} {r['twice'][key]}"] * bool(r["twice"][key])
        out += [f"{m} 배치표에 있으나 서지 않은 포기 {r['rows']['gone']}"] * bool(r["rows"]["gone"])
        if r["rows"]["unexpected"]:
            out.append(f"{m} 솎은 자리에 선 포기 {r['rows']['unexpected']}")
        for o in r["others"]:
            if o.get("shrine_pads"):
                continue
            if o["class"] == "MultiMeshInstance3D" and o["tall"] > FLAT and not o["shader"].endswith(PETALS) and not o["where"].startswith(PROPS):
                out.append(f"{m} 식생 표가 없는 그림 {o['where']} {o['shader']} 키 {o['tall']:.2f} m: 식생이면 catalog를 단다")
    return out


def sheet(head, rows):
    """마크다운 표. 첫 칸 말고는 오른쪽으로 민다."""
    say = lambda cells: "|" + "|".join(f"{c:,}" if isinstance(c, int) else str(c) for c in cells) + "|"
    return [say(head), say(["---"] + ["---:"] * (len(head) - 1)), *map(say, rows), ""]


def summary(maps, before):
    kinds = [*PLAN, *(k for k in ("성목 축소", "미분류") if any(k in r["kinds"] for r in maps.values()))]
    count = lambda r, k: r["kinds"].get(k, {}).get("count", 0)
    zero = lambda m, k: "0" if m in PLAN.get(k, (MAPS,))[0] else "·"  # 가운뎃점은 의도한 0이다

    rows = [[m.upper(), r["count"], *(count(r, k) or zero(m, k) for k in kinds), f"{min(r['visits'].values()):,}~{max(r['visits'].values()):,}"] for m, r in maps.items()]
    if len(maps) > 1:
        rows.append(["합", sum(r["count"] for r in maps.values()), *(sum(count(r, k) for r in maps.values()) for k in kinds), ""])
    out = ["## 포기 수", "", *sheet(["맵", "전체", *kinds, "한자리에 서는 수"], rows)]

    out += ["## 보충 식생 원장과 실제 화면", ""]
    out += sheet(["맵", "조사 행", "산불", "간섭 제거", "지물 바닥", "이동", "누락", "솎은 자리에 섬"],
                 [[m.upper(), *(r["rows"][k] for k in ("due", "burn", "clearance", "footprint", "moved", "gone", "unexpected"))]
                  for m, r in maps.items()])
    out += ["## 심을 땅에 견준 고르기", ""]
    out += sheet(["맵", "심을 땅 ㎡", "포기/㎡", "타일 p10·중앙·p90", "성긴 타일", "덮은 땅", "잎 ㎡/㎡", "빈자리 ㎡", "몫", "곳", "가장 먼 틈 m"], [
        [m.upper(), s["m2"], f"{s['per_m2']:.2f}", f"{s['p10']:.1f}·{s['p50']:.1f}·{s['p90']:.1f}", f"{s['thin']}/{s['tiles']}", f"{s['cover']:.0%}",
         f"{s['leaf_per_m2']:.2f}", b["m2"], f"{b['share']:.1%}", b["patches"], b["widest"]] for m, r in maps.items() for s, b in [(r["sown"], r["bare"])]])

    out += ["## 심을 땅 100 ㎡마다의 포기 · 갈래가 선 20 m 칸 · 치우침", ""]
    out += sheet(["맵", "칸", *PLAN], [[m.upper(), r["sown"]["blocks"], *("{per_100m2} · {blocks} · {skew}".format(**r["kinds"][k]) if count(r, k) else zero(m, k) for k in PLAN)] for m, r in maps.items()])

    out += ["## 0인 갈래", ""]
    for kind, (where, why) in PLAN.items():
        none = [m for m, r in maps.items() if not count(r, kind)]
        for text, found in ((f"의도한 0 {{}}. {why}", [m for m in none if m not in where]), ("**까닭 없는 0 {}**", [m for m in none if m in where]),
                            ("0으로 적어 둔 {}에 섰다. PLAN과 docs/nature/census.md를 고친다", [m for m, r in maps.items() if m not in where and count(r, kind)])):
            out += [f"- {kind}: {text.format(' '.join(found).upper())}"] * bool(found)

    out += ["", "## 땅의 갈래마다 넓이 ㎡ · 포기/㎡", ""]
    out += sheet(["맵", *LANDS], [[m.upper(), *(f"{r['land'][k]['m2']:,} · {r['land'][k]['plants'] / r['land'][k]['m2']:.2f}" if k in r["land"] else "" for k in LANDS)] for m, r in maps.items()])

    out += ["## 가장 성긴 길", "", "길섶과 12 m 안의 숲 바닥이 200 ㎡를 넘는 길만 견준다.", ""]
    for m, r in maps.items():
        thin = sorted((v["per_m2"], road) for road, v in r["roads"].items() if v["m2"] >= 200)[:5]
        out.append(f"- {m.upper()} ({r['sown']['per_m2']:.2f}): " + ", ".join(f"{road} {rate:.2f}" for rate, road in thin))

    if before:
        rows = []
        for m, r in maps.items():
            old = before["maps"].get(m)
            if not old or old["print"] == r["print"]:
                rows.append([m.upper(), "한 포기도 다르지 않다" if old else "이전 수가 없다", *[""] * (len(kinds) + 3)])
                continue
            pairs = [(old["count"], r["count"]), *((count(old, k), count(r, k)) for k in kinds), *((old[a][b], r[a][b]) for a, b in (("sown", "per_m2"), ("sown", "leaf_per_m2"), ("bare", "m2")))]
            rows.append([m.upper(), *("=" if a == b else f"{a:,} → {b:,}" + (f" (×{b / a:.2f})" if a else "") for a, b in pairs)])
        out += ["", "## 앞뒤", "", *sheet(["맵", "전체", *kinds, "포기/㎡", "잎 ㎡/㎡", "빈자리 ㎡"], rows)]
        species = lambda r: {s: n for k in r["kinds"].values() for s, n in k["species"].items()}
        others = lambda r: {f"{o['where']} {o['shader']}".strip(): o["most"] for o in r["others"]}
        for m in [m for m in maps if m in before["maps"]]:
            for what, table in (("종", species), ("식생 표가 없는 그림", others)):
                old, new = table(before["maps"][m]), table(maps[m])
                for text, found in ((f"새 {what}", {k: new[k] for k in new if k not in old}), (f"없어진 {what}", {k: old[k] for k in old if k not in new})):
                    out += [f"- {m.upper()} {text}: " + ", ".join(f"{k} {n:,}" for k, n in found.items())] * bool(found)
    seen = doubts(maps)
    out += ["", "## 볼 것", "", *([f"- {row}" for row in seen] or ["- 없음"])]
    return "\n".join(out) + "\n", seen


def write(out, source, maps, gaps, failed, before):
    """수치, 빈 좌표, 표를 적고 끝나는 값을 준다."""
    (out / "census.json").write_text(json.dumps({"source": source, "failed": failed, "maps": maps}, ensure_ascii=False, indent=1) + "\n")
    with (out / "gaps.csv").open("w", newline="") as stream:
        csv.writer(stream).writerows([GAPS, *gaps])
    text, seen = summary(maps, before) if maps else ("", [])
    (out / "summary.md").write_text(text)
    print(f"\n판 {source}\n\n{text}", end="")
    if failed:
        print(f"\n세지 못한 맵: {' '.join(failed)}")
    return 2 if failed else int(bool(seen))


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("--out", type=Path, required=True)
    ask.add_argument("--game", type=Path, default=HERE.parents[2])
    ask.add_argument("--maps", default=MAPS)
    ask.add_argument("--before", type=Path)
    ask.add_argument("--keep", action="store_true")
    args = ask.parse_args()
    for tool in ("godot", "xvfb-run"):
        if not shutil.which(tool):
            ask.error(f"{tool}이 PATH에 없다")
    game, out = args.game.resolve(), args.out.resolve()
    if out == game or game in out.parents:
        ask.error("--out은 프로젝트 밖이어야 한다")
    if not args.maps or set(args.maps) - set(MAPS):
        ask.error("--maps는 a부터 o까지의 글자다")
    before = json.loads(args.before.read_text()) if args.before else None

    changed, source = refresh(game, out / "game")
    if changed:
        godot(out, out / "log/import.log", "godot", "--headless", "--path", out / "game", "--import")
    for name in ("raw", "plants"):
        (out / name).mkdir(exist_ok=True)
    maps, gaps, failed = {}, [], []
    for m in dict.fromkeys(args.maps):
        began = time.monotonic()
        try:
            collect(out, m)
        except RuntimeError as err:
            failed.append(m)
            print(f"{m}: {err}", flush=True)
            continue
        maps[m], rows, plants, meta = measure(out / "raw", m)
        maps[m]["rows"], gone = planned(out / "game", m, meta, plants)
        gaps += rows + gone
        np.savez_compressed(out / "plants" / f"{m}.npz", **plants)
        if not args.keep:
            for old in (out / "raw").glob(f"{m}.*"):
                old.unlink()
        print(f"{m}: {maps[m]['count']:,}포기, {time.monotonic() - began:.0f}초", flush=True)

    sys.exit(write(out, source, maps, gaps, failed, before))


if __name__ == "__main__":
    main()
