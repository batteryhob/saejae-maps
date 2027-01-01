#!/usr/bin/env python3
"""J, K, L에 실제로 선 산 나무, 탄 나무, 고사목, 부러진 줄기, 밑동, 통나무를 세고 K와 L에서 다른 것과 겹친 자리를 잰다.

python3 -B tools/woodland/audit/charcheck.py --out <프로젝트 밖 폴더>            이 프로젝트의 세 맵
  --game <폴더>   다른 판을 본다. art, maps, src, fonts, project.godot, main.tscn이 있으면 된다
  --maps kl       고른 맵만 본다
  --read          Godot를 띄우지 않고 <out>/raw에 적힌 것을 다시 잰다
  --faults        적힌 것에 일부러 잘못을 넣어 잡는지, 잘못이 아닌 것은 두는지 본다. --read와 같이 Godot를 띄우지 않는다

godot 4.7.2, xvfb-run, numpy, scipy가 있어야 한다. Godot는 한 번에 하나만 띄운다.
끝나는 값: 0 결함 없음, 1 결함 있음, 2 재지 못함. 경보와 결함의 뜻, 한계는 docs/nature/charcheck.md에 있다.
"""
import argparse
import copy
import json
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import ConvexHull

import census
from rooting import Land, follow, smooth

census.SCRIPT = Path("tools/woodland/audit/charcheck.gd")
NAMES = {"living": "산 나무", "burnt": "탄 나무", "trunk": "부러진 줄기", "stump": "밑동", "log": "통나무"}
SIGHTS = ("단서 시선", "앞길 시선", "전투터 시선")
KINDS = ("돌과 암반", "관목", "통나무와 줄기", "길", "다리", "전투터", "차는 줄", "물건 곁", *SIGHTS, "벽과 충돌 지물")
SPOTS = {"arena": "전투터", "kick": "차는 줄", "prop": "물건 곁"}
LOW = 2.2  # 이 높이(m)까지를 사람이 부딪거나 마주 보는 몸통으로 본다
GRAIN = 0.0025  # 겉에 찍는 점 하나의 넓이(㎡). 5 cm 간격이다
BAND = 0.1
THICK = 0.4  # 정점 색 G가 이 값 이상인 데가 굵은 몸통이다. 1이 반지름 30 cm다
UNDER = -0.1  # 그물에서 이보다 낮은 가장자리는 땅속에 두려고 열어 둔 것이다(m). small_trees.py의 bared와 같다
CLEARED = 5.5  # 카메라에서 사람까지(m). 이 사이의 줄기는 clear.gdshaderinc가 지운다
# 여기부터 결함이다
SUNK = 0.4  # 줄기가 돌에 잠긴 높이, 통나무가 돌에 뚫린 길이(m)
SHOWN = 0.30  # 땅 위로 드러난 겉의 넓이(㎡)가 이보다 좁다. 화면에서 0.28은 조각으로, 0.37은 밑동으로 보였다
HANG = 0.15  # 선 줄기의 밑 둘레나 통나무의 한 마디가 땅에서 뜬 틈(m)


# 읽기 -----------------------------------------------------------------------------

class Map:
    def __init__(self, raw, m):
        self.sheet = json.loads((raw / f"{m}.json").read_text())
        self.word = np.fromfile(raw / f"{m}.bin", "<f4")
        ox, oz, self.cell, wide, _ = self.sheet["grid"]
        self.origin = np.array([ox, oz])
        self.land = self.cut(self.sheet["heights"], int(wide)).astype(float)
        self.meshes = {}
        for key, (points, order, colour, normal) in self.sheet["meshes"].items():
            index = self.word[order[0]:order[0] + order[1]].view("<i4").reshape(-1, 3)
            self.meshes[key] = (self.cut(points, 3).astype(float), index, self.cut(colour, 4), self.cut(normal, 3))
        self.stems = [Stem(self, row) for row in self.sheet["stems"]]
        standing = {s.key for s in self.stems if s.what != "log"} if self.sheet["burnt"] else ()
        self.brims = {key: brim(key, *self.meshes[key][:3]) for key in sorted(standing)}
        self.stones, self.shrubs = [], []
        for what, key, data, wide in self.sheet["others"]:
            for row in self.cut(data, wide).astype(float):
                pose = row[:12].reshape(3, 4)
                if what == "shrub":
                    self.shrubs.append(Shrub(self, key, pose, row[16:20]))
                elif not key.startswith("gravel"):  # 자갈은 발밑에 깔리는 그림이라 나무와 겹쳐도 된다
                    self.stones.append(Solid(key, pose, self.meshes[key]))
        self.lines = self.cut(self.sheet["lines"], 7).astype(float)
        self.tracks = np.array([row for _, deck, row, poly in self.sheet["roads"] if not deck and not poly])
        self.pads = [np.array(poly) for _, deck, _, poly in self.sheet["roads"] if poly]
        self.decks = [(name, np.array(row)) for name, deck, row, _ in self.sheet["roads"] if deck]

    def cut(self, at, wide):
        return self.word[at[0]:at[0] + at[1]].reshape(-1, wide)

    def ground(self):
        return Land(self.land, self.origin, self.cell)

    def height(self, p):
        return self.ground().soil(p)[0]

    def above(self, points):
        return points[:, 1] - self.height(points[:, [0, 2]])


class Stem:
    """나무나 잔해 하나. 점은 셰이더가 세우는 그대로다."""

    def __init__(self, where, row):
        self.map = where
        self.what, self.key, self.sown, pose, self.tag, _, self.walled, self.touch = row
        self.pose = np.array(pose, float).reshape(3, 4)
        self.at = self.pose[:, 3]
        self._wood = None

    def __str__(self):
        born = "" if self.what in ("living", "log") else " 심은" if self.sown else " 더한"
        return f"{NAMES[self.what]}{born} {self.key} ({self.at[0]:.1f}, {self.at[1]:.1f}, {self.at[2]:.1f})"

    def wood(self):
        """세계에 선 삼각형 T×3×3과, 굵은 몸통에 드는지."""
        if self._wood is None:
            points, order, colour, normal = self.map.meshes[self.key]
            if self.what in ("living", "burnt"):
                v = points.copy()
                envelope(v, self.tag)
                v = follow(self.map.ground(), v, normal, colour[:, 1], 0.30, self.pose[:, :3], self.at)
            else:
                v = points @ self.pose[:, :3].T + self.at
            self._wood = v[order], (colour[order][:, :, 1] >= THICK).all(1)
        return self._wood

    def hang(self, where):
        """밑 둘레가 where의 땅에서 가장 높이 뜬 틈. 음수는 가장 얕은 데가 묻힌 깊이다."""
        face, side = self.map.brims[self.key]
        tri, _ = self.wood()
        return where.above(across(where, tri[face, side], tri[face, (side + 1) % 3])).max()

    def skin(self):
        """땅 위로 LOW까지 드러난 겉의 점, 점마다의 넓이, 땅에서의 높이, 굵은 몸통인지."""
        tri, bole = self.wood()
        use = tri[:, :, 1].min(1) < self.map.height(tri[:, :, [0, 2]].mean(1)) + LOW
        points, area, which = sprinkle(tri[use])
        up = self.map.above(points)
        keep = (up > 0) & (up < LOW)
        return points[keep], area[keep], up[keep], bole[use][which][keep]


def envelope(v, tag):
    """art/d/forest/silhouette.gdshaderinc의 tree_envelope()."""
    if tag < 0.10 or tag > 0.85:
        return
    high = v[:, 1] > 0.9
    x, y, z = v[high].T
    height, a = y - 0.9, smooth(0.9, 5.2, y)
    turn = a * (1 - a)
    if tag < 0.42:
        new = x * (1 - 0.185 * a) + 0.088 * height + 1.14 * turn, y + 0.099 * height * a, z * (1 - 0.116 * a) - 0.083 * height
    else:
        new = x * (1 + 0.118 * a) - 0.132 * height, y - 0.128 * height * a, z * (1 + 0.039 * a) + 0.92 * turn
    v[high] = np.stack(new, 1)


def brim(key, points, order, colour):
    """선 줄기의 밑 둘레를 이루는 변마다 삼각형과 그 안의 번호.
    줄기는 밑이 열린 통이라, 짝이 없는 변을 이으면 그 둘레가 고리로 나온다. 굵은 몸통의 가장 낮은 점이 놓인 고리를 준다.
    땅속에서 따로 시작하는 굵은 줄기가 더 있으면 그 고리도 준다. 뿌리 끝은 가늘어서 들지 않는다."""
    name = np.unique(points.round(4), axis=0, return_inverse=True)[1].reshape(-1)  # 이음매에서 겹친 점은 한 점이다
    ends = name[order[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)]
    _, same, used = np.unique(np.sort(ends, 1), axis=0, return_inverse=True, return_counts=True)
    rim = np.flatnonzero((used[same.reshape(-1)] % 2 == 1) & (ends[:, 0] != ends[:, 1]))
    wood = np.unique(order[(colour[order][:, :, 1] >= THICK).all(1)])
    edge = wood[np.isin(name[wood], ends[rim])]
    if not len(edge) or points[edge, 1].min() > points[wood, 1].min():
        raise ValueError(f"{key}에서 줄기 밑 둘레를 찾지 못했다")
    ring = connected_components(coo_matrix((np.ones(len(rim)), ends[rim].T), (len(name),) * 2), directed=False)[1]
    base = edge[points[edge, 1] <= max(UNDER, points[edge, 1].min())]
    rim = rim[np.isin(ring[ends[rim, 0]], ring[name[base]])]
    return rim // 3, rim % 3


def across(where, a, b):
    """선분마다의 두 끝과, 그 밑에서 땅의 삼각형이 바뀌는 자리. 그 사이는 땅이 평평하므로 틈이 가장 큰 데는 이 점들 가운데 있다."""
    p, q = ((v[:, [0, 2]] - where.origin) / where.cell for v in (a, b))
    out = [a, b]
    for way in ((1, 0), (0, 1), (1, 1), (1, -1)):  # 칸의 두 변과 두 대각선
        s, e = p @ way, q @ way
        for k in range(1, int(np.abs(e - s).max()) + 2):
            with np.errstate(divide="ignore", invalid="ignore"):
                t = (np.where(e > s, np.floor(s) + k, np.ceil(s) - k) - s) / (e - s)
            cut = (t > 0) & (t < 1)
            out.append(a[cut] + t[cut, None] * (b - a)[cut])
    return np.concatenate(out)


def sprinkle(tri):
    """삼각형 겉에 고르게 찍은 점, 점마다의 넓이, 어느 삼각형의 것인지."""
    size = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
    n = np.maximum(1, np.ceil(size / GRAIN)).astype(int)
    which = np.repeat(np.arange(len(tri)), n)
    k = np.arange(len(which))
    u, v = (k * 0.7548776662) % 1, (k * 0.5698402910) % 1
    flip = u + v > 1
    u[flip], v[flip] = 1 - u[flip], 1 - v[flip]
    a, b, c = tri[which].transpose(1, 0, 2)
    return a + u[:, None] * (b - a) + v[:, None] * (c - a), (size / n)[which], which


class Solid:
    """돌 하나. 돌의 그물은 모두 닫혀 있다."""

    def __init__(self, key, pose, mesh):
        self.key, self.at = key, pose[:, 3]
        v = mesh[0] @ pose[:, :3].T + pose[:, 3]
        self.tri = v[mesh[1]]
        self.lo, self.hi = v.min(0), v.max(0)
        self.wide = np.linalg.norm(pose[:, 0])  # 돌의 그물은 폭이 1 m다

    def holds(self, points):
        """점마다 돌 속인가. 둘러싼 입체각으로 본다."""
        out = np.zeros(len(points), bool)
        near = np.flatnonzero(((points > self.lo) & (points < self.hi)).all(1))
        for part in np.array_split(near, len(near) * len(self.tri) // 1_000_000 + 1):
            a, b, c = np.moveaxis(self.tri[None] - points[part, None, None], 2, 0)
            la, lb, lc = (np.linalg.norm(v, axis=2) for v in (a, b, c))
            solid = (a * np.cross(b, c)).sum(2)
            flat = la * lb * lc + (a * b).sum(2) * lc + (b * c).sum(2) * la + (c * a).sum(2) * lb
            out[part] = np.abs(np.arctan2(solid, flat).sum(1)) > np.pi
        return out

    def __str__(self):
        return f"{self.key} 폭 {self.wide:.1f} m ({self.at[0]:.1f}, {self.at[2]:.1f})"


class Shrub:
    def __init__(self, where, key, pose, custom):
        self.key, self.at = key, pose[:, 3]
        points, order, colour, _ = where.meshes[key]
        at = points @ pose[:, :3].T
        at[:, 1] += at[:, [0, 2]] @ custom[:2] * (1 - 0.7 * smooth(0.10, 1.30, points[:, 1]))
        self.limbs = at[order[(np.rint(colour[order][:, :, 3] * 8) == 0).all(1)]] + self.at  # 잎을 뺀 가지
        self.wide = np.linalg.norm((self.limbs - self.at)[:, :, [0, 2]], axis=2).max()

    def __str__(self):
        return f"{self.key} ({self.at[0]:.1f}, {self.at[2]:.1f})"


# 재기 -----------------------------------------------------------------------------

def stand_in(stem, stone):
    """(돌 속에 든 몫, 돌에 잠긴 높이 또는 뚫린 길이, 드러난 몸통이 양쪽에 있는가)."""
    points, area, up, bole = stem.skin()
    held = stone.holds(points)
    if not held.any():
        return None
    share = area[held].sum() / area.sum()
    if stem.what == "log":
        way = stem.pose[:, 0]
        run = (points - stem.at) @ way
        step = np.floor(run[bole] / BAND).astype(int)
        weight, hold = area[bole], held[bole]
    else:
        step, weight, hold = np.floor(up[bole] / BAND).astype(int), area[bole], held[bole]
    if not len(step):
        return share, 0.0, False
    step -= step.min()
    full = np.bincount(step, weight) > 0
    most = np.bincount(step, weight * hold) / np.maximum(np.bincount(step, weight), 1e-9) >= 0.5
    if stem.what != "log":  # 밑에서부터 둘레의 반 넘게 돌 속인 데까지
        last = np.flatnonzero(full & ~most)
        return share, (last[0] if len(last) else len(most)) * BAND, False
    inside = np.flatnonzero(most)
    if not len(inside):
        return share, 0.0, False
    return share, len(inside) * BAND, bool((full & ~most)[:inside[0]].any() and (full & ~most)[inside[-1]:].any())


def along(p, a, b):
    """점마다 선분까지의 거리, 선분 위의 자리(0..1), 왼쪽인가. p는 P×2, a와 b는 2나 N×2다."""
    ab = b - a
    v = p[:, None] - a
    t = np.clip((v * ab).sum(-1) / np.maximum((ab * ab).sum(-1), 1e-9), 0, 1)
    v = v - t[..., None] * ab
    return np.linalg.norm(v, axis=-1), t, v[..., 0] * ab[..., 1] - v[..., 1] * ab[..., 0] > 0


def edge(where, p):
    """걷는 길의 가장자리에서 떨어진 거리. 안쪽은 음수다. land.gd의 Road.edge()와 같다. 12 m 밖의 길은 보지 않는다."""
    best = np.full(len(p), np.inf)
    mid = p.mean(0, keepdims=True)
    reach = 12 + np.linalg.norm(p - mid, axis=1).max()
    a, b, wide = where.tracks[:, :2], where.tracks[:, 2:4], where.tracks[:, 4:8]
    near = along(mid, a, b)[0][0] < reach + wide.max(1)
    if near.any():
        gap, t, left = along(p, a[near], b[near])
        wide = wide[near]
        best = (gap - np.where(left, wide[:, 0] + (wide[:, 1] - wide[:, 0]) * t, wide[:, 2] + (wide[:, 3] - wide[:, 2]) * t)).min(1)
    for ring in where.pads:
        if (mid[0] < ring.min(0) - reach).any() or (mid[0] > ring.max(0) + reach).any():
            continue
        a, b = ring, np.roll(ring, -1, 0)
        with np.errstate(divide="ignore", invalid="ignore"):
            cross = ((a[:, 1] > p[:, 1:]) != (b[:, 1] > p[:, 1:])) & (p[:, :1] < (b - a)[:, 0] * (p[:, 1:] - a[:, 1]) / (b - a)[:, 1] + a[:, 0])
        gap = along(p, a, b)[0].min(1)
        best = np.minimum(best, np.where(cross.sum(1) % 2, -gap, gap))
    return best


def strike(eye, goal, tri):
    """선마다 줄기에 맞는가. 눈에서 CLEARED 안쪽은 지워지므로 치지 않는다."""
    out = np.zeros(len(eye), bool)
    first = CLEARED / np.linalg.norm(goal - eye, axis=1)
    a, e1, e2 = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    for part in np.array_split(np.arange(len(eye)), len(eye) * len(tri) // 1_000_000 + 1):
        ray = (goal[part] - eye[part])[:, None]
        h = np.cross(ray, e2[None])
        det = (e1 * h).sum(2)
        with np.errstate(divide="ignore", invalid="ignore"):
            s = eye[part][:, None] - a
            u = (s * h).sum(2) / det
            q = np.cross(s, e1[None])
            v = (ray * q).sum(2) / det
            t = (e2 * q).sum(2) / det
            out[part] = ((np.abs(det) > 1e-12) & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > first[part][:, None]) & (t < 1)).any(1)
    return out


def judge(where, stem):
    """둘레를 원으로 보면 닿는 것마다 (무엇, 이름, 그물이 닿았는가, 결함인가, 잰 값). 원이 닿은 것까지가 경보다."""
    points, _, up, bole = stem.skin()
    foot = stem.at[[0, 2]]
    if not len(points):  # 다 묻혔다. seat()가 잡는다
        return
    flat = points[:, [0, 2]]
    low = np.linalg.norm(flat - foot, axis=1).max()
    for stone in where.stones:
        if np.linalg.norm(stone.at[[0, 2]] - foot) < low + stone.wide / 2:
            share, deep, through = stand_in(stem, stone) or (0, 0, False)
            bad = share >= 0.5 or deep >= SUNK and (through or stem.what != "log")
            yield "돌과 암반", str(stone), share > 0, bad, f"겉의 {share:.0%}가 돌 속, 잠긴 데 {deep:.1f} m"
    thick = points[bole] if stem.what in ("stump", "log") else points[bole & (up > 0.3) & (up < 1.3)]
    hull = ConvexHull(thick, qhull_options="QJ").equations if len(thick) > 9 else None  # 거의 묻힌 밑동은 몸통이 없다
    for shrub in where.shrubs:
        if np.linalg.norm(shrub.at[[0, 2]] - foot) < low + shrub.wide:
            limb, area, _ = sprinkle(shrub.limbs)
            inside = (limb @ hull[:, :3].T + hull[:, 3] < 0).all(1) if hull is not None else np.zeros(len(limb), bool)
            share = area[inside].sum() / area.sum()
            yield "관목", str(shrub), share > 0, share > 0, f"가지의 {share:.1%}가 몸통 속"
    for other in where.stems if stem.what == "log" else []:
        if other is not stem and np.linalg.norm(other.at[[0, 2]] - foot) < low + 0.5:
            p, _, _, core = other.skin()
            inside = (p @ hull[:, :3].T + hull[:, 3] < 0).all(1)
            yield "통나무와 줄기", str(other), bool(inside.any()), bool((inside & core).any()), "굵은 몸통끼리 박힘"
    if edge(where, foot[None])[0] < low:
        gap = edge(where, flat).min()
        yield "길", "길", gap < 0, gap < 0, f"길 가장자리에서 {gap:.2f} m"
    for why, ax, az, bx, bz, wide in where.sheet["spots"]:
        a, b = np.array([ax, az]), np.array([bx, bz])
        if along(foot[None], a, b)[0][0] - wide < low:
            gap = along(flat, a, b)[0].min() - wide
            yield SPOTS[why], f"({ax:.1f}, {az:.1f})", gap < 0, gap < 0, f"비운 자리의 가장자리에서 {gap:.2f} m"
    tri, _ = stem.wood()
    v = tri.reshape(-1, 3)
    wide = np.linalg.norm(v[:, [0, 2]] - foot, axis=1).max()
    for name, row in where.decks:
        if along(foot[None], row[:2], row[2:4])[0][0] - row[4:8].max() < wide:
            gap, t, _ = along(v[:, [0, 2]], row[:2], row[2:4])
            over = v[:, 1] - (row[8] + (row[9] - row[8]) * t)
            hit = (gap < row[4:8].max()) & (over > -0.2) & (over < LOW)
            yield "다리", name, bool(hit.any()), bool(hit.any()), f"다리에 걸친 점 {hit.sum()}개"
    yield from hides(where, stem, tri, wide)
    for name in stem.touch + ["벽선 뒤 바위 속"] * stem.walled:
        yield "벽과 충돌 지물", name, True, True, "몸통이 겹침"


def hides(where, stem, tri, wide):
    """단서와 앞길과 전투터를 보는 선. 수관의 둘레를 지나면 경보, 줄기나 가지가 막으면 결함이다. 앞의 둘은 land.gd가 가리면 안 된다고 정한 선이다."""
    kind, eye, goal = where.lines[:, 0], where.lines[:, 1:4], where.lines[:, 4:7]
    ab = (goal - eye)[:, [0, 2]]
    t = np.clip(((stem.at - eye)[:, [0, 2]] * ab).sum(1) / (ab ** 2).sum(1), 0, 1)
    gap = np.linalg.norm((eye - stem.at)[:, [0, 2]] + t[:, None] * ab, axis=1)
    y = eye[:, 1] + (goal - eye)[:, 1] * t
    near = np.flatnonzero((gap < wide) & (y > tri[:, :, 1].min()) & (y < tri[:, :, 1].max()))
    for j, hit in zip(near, strike(eye[near], goal[near], tri) if len(near) else []):
        yield SIGHTS[int(kind[j])], f"({eye[j, 0]:.0f}, {eye[j, 2]:.0f})에서 ({goal[j, 0]:.0f}, {goal[j, 2]:.0f})", bool(hit), bool(hit), "선이 막힘"


def seat(where, stem):
    """땅에 앉은 모양이 잘못이면 (까닭, 잰 값)."""
    tri, bole = stem.wood()
    shown = stem.skin()[1].sum()
    if shown < SHOWN:
        top = where.above(tri.reshape(-1, 3)).max()
        return "묻힘", f"드러난 겉 {shown:.2f} ㎡, 가장 높은 데가 땅 {'위' if top > 0 else '밑'} {abs(top) * 100:.0f} cm"
    if stem.what == "log":
        points, _, _ = sprinkle(tri[bole])
        run = (points - stem.at) @ stem.pose[:, 0]
        run = np.floor((run - run.min()) / np.ptp(run) * 12)
        gap = where.above(points)
        gap = np.array([gap[run == k].min() for k in range(12)])  # 길이를 열둘로 나눈 마디마다 밑이 빈 높이
        if gap.max() > HANG:
            return "뜸", f"길이의 {(gap > HANG).sum()}/12에서 밑이 비었고 틈은 최대 {gap.max():.2f} m"
        return None
    gap = stem.hang(where)
    if gap > HANG:
        return "뜸", f"밑 둘레가 땅에서 {gap:.2f} m까지 떴다"
    return None


# 세기 -----------------------------------------------------------------------------

def tally(where):
    """갈래마다의 수와, 서로 어긋난 것."""
    sheet, stems = where.sheet, where.stems
    n = Counter((s.what, bool(s.sown)) for s in stems)
    out = {what: [n[what, True], n[what, False]] for what in NAMES}
    wrong = []
    planted = sum(v[0] for v in out.values())
    if planted != sheet["sown"]:
        wrong.append(f"배치표는 {sheet['sown']}그루인데 그 자리에 선 것은 {planted}")
    if out["living"][1]:
        wrong.append(f"배치표에 없는 산 나무 {out['living'][1]}그루")
    said = {"burnt": "snag", "trunk": "broken", "stump": "stump", "log": "log"}
    for what, name in said.items():
        if sum(out[what]) != sheet["counts"].get(name, 0):
            wrong.append(f"{NAMES[what]}: 그려지는 것 {sum(out[what])}, 게임이 센 것 {sheet['counts'].get(name, 0)}")
    pines = sum(s.what == "living" and bool(s.touch) for s in stems)  # 산 나무로 남아 제 충돌과 겹치는 소나무. 겹침을 묻는 질의가 도는지도 여기서 드러난다
    if pines != sheet["pines"]:
        wrong.append(f"충돌 소나무 {sheet['pines']}그루 가운데 산 나무와 겹친 것이 {pines}")
    at = np.array([s.at for s in stems])
    for i, s in enumerate(stems):
        for j in np.flatnonzero(np.linalg.norm(at[i + 1:, [0, 2]] - s.at[[0, 2]], axis=1) < 0.3) + i + 1:
            wrong.append(f"겹쳐 섬: {s}와 {stems[j]}")
    walk = sheet["walk"]
    for key, why in (("twice", "두 번 그려짐"), ("missing", "그려지지 않음"), ("strange", "목록에 없는 것이 그려짐")):
        if walk[key]:
            x, z, fx, fz, _ = walk[key][0]
            wrong.append(f"걸으며 {why} {len(walk[key])}번. 처음은 ({x:.0f}, {z:.0f})에서 ({fx:.1f}, {fz:.1f})")
    return out, wrong


def measure(where):
    count, wrong = tally(where)
    seen = {kind: {"new": [0, 0, 0], "living": [0, 0, 0]} for kind in KINDS}
    defects = []
    if where.sheet["burnt"]:
        for stem in where.stems:
            who = "living" if stem.what == "living" else "new"
            if who == "living" and stem.touch:  # 맵이 충돌과 함께 세운 소나무. 일부러 길 위에 두기도 하므로 견주지 않는다
                continue
            road = edge(where, stem.at[[0, 2]][None])[0]
            row = {"what": str(stem), "at": stem.at.round(1).tolist(), "road": round(float(road), 1) if road < 12 else None}
            for kind, name, touch, bad, note in judge(where, stem):
                for k, yes in enumerate((True, touch, bad)):
                    seen[kind][who][k] += int(yes)
                if bad and who == "new":
                    defects.append({**row, "why": kind, "with": name, "note": note})
            low = seat(where, stem) if who == "new" else None
            if low:
                defects.append({**row, "why": low[0], "with": "땅", "note": low[1]})
    tall = {what: round(min(float(where.above(s.wood()[0].reshape(-1, 3)).max()) for s in where.stems if s.what == what), 1)
            for what in ("living", "burnt") if sum(count[what])}
    return {"title": where.sheet["title"], "count": count, "lowest": tall, "wrong": wrong, "sown": where.sheet["sown"], "seen": seen, "defects": defects,
            "stops": where.sheet["walk"]["stops"]}


# 잡는지 보기 -----------------------------------------------------------------------

def moved(stem, x=None, z=None, lift=0.0):
    """자리를 옮긴 사본. 땅에서의 높이는 그대로 두고 lift만큼 올린다."""
    out = copy.copy(stem)
    out.pose = stem.pose.copy()
    x, z = stem.at[0] if x is None else x, stem.at[2] if z is None else z
    base = stem.map.height(np.array([[x, z]]))[0]
    out.pose[:, 3] = x, stem.at[1] - stem.map.height(stem.at[[0, 2]][None])[0] + base + lift, z
    out.at, out._wood = out.pose[:, 3], None
    return out


def lifted(stem, lift):
    """땅에 앉은 꼴 그대로 통째로 든 사본. 나무는 밑동 셰이더가 땅까지 늘이므로 moved()로 자리를 올려서는 뜨지 않는다."""
    out, (tri, bole) = copy.copy(stem), stem.wood()
    out._wood = tri + [0, lift, 0], bole
    return out


def faults(where):
    """일부러 넣은 잘못을 잡는지, 잘못이 아닌 것을 그냥 두는지 본다. 하나라도 틀리면 참을 준다. 그 갈래가 없는 맵에서는 넘긴다."""
    pick = lambda what: max((s for s in where.stems if s.what == what and not seat(where, s)), key=lambda s: s.key, default=None)
    trunk, stump, log, living = map(pick, ("trunk", "stump", "log", "living"))
    burnt = list({s.key: s for s in where.stems if s.what == "burnt"}.values())  # 수형마다 한 그루
    big = max(where.stones, key=lambda r: r.hi[1] - where.height(r.at[[0, 2]][None])[0])
    row = where.tracks[len(where.tracks) // 2]
    arena = next(r for r in where.sheet["spots"] if r[0] == "arena")
    kinds = lambda place, stem: {k for k, _, _, bad, _ in judge(place, stem) if bad}
    sits = lambda place, stem: (seat(place, stem) or "")[:1]

    def before(kind):
        """그 시선의 눈에서 7 m 앞. 선이 줄기보다 낮게 지나는 데를 고른다."""
        eye, goal = where.lines[where.lines[:, 0] == kind][:, 1:].reshape(-1, 2, 3).transpose(1, 0, 2)
        long = np.linalg.norm(goal - eye, axis=1)
        at = (eye + (goal - eye) * (7 / long)[:, None])[long > 12]
        return at[np.flatnonzero((where.above(at) > 0.3) & (where.above(at) < 1.8))[0]][[0, 2]]

    def without():
        out = copy.copy(where)
        out.stems = [s for s in where.stems if s is not trunk]
        return tally(out)[1]

    def twice():
        out = copy.copy(where)
        out.stems = [*where.stems, moved(living, *trunk.at[[0, 2]])]
        return [w for w in tally(out)[1] if "겹쳐" in w]

    def bush(stem):
        out, shrub = copy.copy(where), copy.copy(where.shrubs[0])
        shrub.limbs, shrub.at = shrub.limbs - shrub.at + stem.at, stem.at
        out.shrubs = [shrub]
        return kinds(out, stem)

    def dug():
        """통나무의 가운데 밑을 2 m 판다."""
        out = copy.copy(where)
        out.land = where.land.copy()
        i, j = np.rint((log.at[[0, 2]] - where.origin) / where.cell).astype(int)
        out.land[j, i] -= 2
        return sits(out, log)

    def tilted(stem):
        """땅을 기울여 밑 둘레의 한쪽은 띄우고 맞은쪽은 더 묻는다. 줄기는 기울이기 전의 땅에 앉은 그대로다."""
        out = copy.copy(where)
        out.land = where.land - 10 * (where.origin[0] + where.cell * np.arange(where.land.shape[1]) - stem.at[0])
        return sits(out, stem)

    def holed(stem):
        """밑동의 한쪽을 2 m 높이까지 떼어 낸 그물로 세운다."""
        points, order, colour, normal = where.meshes[stem.key]
        spot = points[order].mean(1)
        order = order[(spot[:, 0] < 0) | (spot[:, 1] > 2)]
        out, tree = copy.copy(where), copy.copy(stem)
        out.meshes = {stem.key: (points, order, colour, normal)}
        out.brims = {stem.key: brim(stem.key, points, order, colour)}
        tree.map, tree._wood = out, None
        return sits(out, tree)

    tests = [
        (trunk, "부러진 줄기 하나를 목록에서 뺌", lambda: without()),
        (trunk, "부러진 줄기 자리에 산 나무를 겹쳐 세움", lambda: twice()),
        (stump, "밑동을 가장 높은 돌 가운데에 심음", lambda: "돌과 암반" in kinds(where, moved(stump, *big.at[[0, 2]]))),
        (log, "통나무를 그 돌에 꿰뚫음", lambda: "돌과 암반" in kinds(where, moved(log, *big.at[[0, 2]]))),
        (trunk, "관목을 부러진 줄기 속에 심음", lambda: "관목" in bush(trunk)),
        (log, "관목을 통나무 속에 심음", lambda: "관목" in bush(log)),
        (log, "통나무를 산 나무의 밑동에 눕힘", lambda: "통나무와 줄기" in kinds(where, moved(log, *living.at[[0, 2]]))),
        (trunk, "부러진 줄기를 길 가운데에 세움", lambda: "길" in kinds(where, moved(trunk, *(row[:2] + row[2:4]) / 2))),
        (trunk, "부러진 줄기를 전투터 가운데에 세움", lambda: "전투터" in kinds(where, moved(trunk, *arena[1:3]))),
        *[(trunk, f"부러진 줄기를 {name}의 눈앞에 세움", lambda k=k, name=name: name in kinds(where, moved(trunk, *before(k)))) for k, name in enumerate(SIGHTS)],
        (stump, "밑동을 1 m 묻음", lambda: sits(where, moved(stump, lift=-1.0)) == ("묻힘",)),
        (log, "통나무를 1 m 띄움", lambda: sits(where, moved(log, lift=1.0)) == ("뜸",)),
        (log, "통나무의 가운데 밑을 팜", lambda: dug() == ("뜸",)),
        (trunk, "부러진 줄기를 1 m 띄움", lambda: sits(where, moved(trunk, lift=1.0)) == ("뜸",)),
        (burnt or None, "탄 나무를 수형마다 1 m 띄움", lambda: all(sits(where, lifted(s, 1.0)) == ("뜸",) for s in burnt)),
        (burnt or None, "탄 나무의 한쪽 땅을 수형마다 낮춤", lambda: all(tilted(s) == ("뜸",) for s in burnt)),
        (burnt or None, "탄 나무 밑동의 한쪽을 수형마다 떼어 냄", lambda: all(holed(s) == ("뜸",) for s in burnt)),
        (burnt or None, "탄 나무를 수형마다 20 cm 들었으나 밑 둘레는 아직 땅속", lambda: not any(sits(where, lifted(s, 0.2)) for s in burnt)),
    ]
    missed = 0
    for stem, name, test in tests:
        right = "넘김" if stem is None else "맞음" if test() else "틀림"
        missed += right == "틀림"
        print(f"  {where.sheet['map'].upper()} {right}  {name}")
    return missed > 0


# 적기 -----------------------------------------------------------------------------

def summary(stamp, maps):
    pair = lambda v: f"{sum(v)} ({v[0]}+{v[1]})"
    rows = [f"지문 `{stamp}`", "", "괄호는 배치표의 나무가 탄 것과 새로 더한 것이다.", "", "|맵|산 나무|탄 나무|더한 고사목|부러진 줄기|밑동|통나무|배치표|걸으며 센 자리|", "|---|" + "---:|" * 8]
    for m, r in maps.items():
        c = r["count"]
        rows.append(f"|{m.upper()}|{sum(c['living'])}|{c['burnt'][0]}|{c['burnt'][1]}|{pair(c['trunk'])}|{pair(c['stump'])}|{sum(c['log'])}|{r['sown']}|{r['stops']}|")
    rows += ["", "가장 낮은 나무의 키(m): " + ", ".join(f"{m.upper()} " + " ".join(f"{NAMES[k]} {v}" for k, v in r["lowest"].items()) for m, r in maps.items())]
    burnt = {m: r for m, r in maps.items() if sum(r["count"]["burnt"])}
    if burnt:
        rows += ["", "탄 나무와 잔해가 원으로 본 경보 → 그물이 닿음 → 결함인 수. 괄호는 같은 맵의 산 나무다.", "", "|상대|" + "|".join(m.upper() for m in burnt) + "|", "|---|" + "---|" * len(burnt)]
        for kind in KINDS:
            rows.append(f"|{kind}|" + "|".join("{} → {} → {} ({} → {} → {})".format(*r["seen"][kind]["new"], *r["seen"][kind]["living"]) for r in burnt.values()) + "|")
    rows += ["", "결함"]
    for m, r in maps.items():
        rows += [f"- {m.upper()} 수: {w}" for w in r["wrong"]]
        for d in r["defects"]:
            road = f"길에서 {d['road']} m" if d["road"] is not None else "길에서 12 m 밖"
            rows.append(f"- {m.upper()} {d['why']}: {d['what']}" + (f" × {d['with']}" if d["with"] not in ("땅", "길") else "") + f". {d['note']}. {road}")
    if rows[-1] == "결함":
        rows[-1] = "결함 없음"
    return "\n".join(rows) + "\n"


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("--out", type=Path, required=True)
    ask.add_argument("--game", type=Path, default=census.HERE.parents[2])
    ask.add_argument("--maps", default="jkl")
    ask.add_argument("--read", action="store_true")
    ask.add_argument("--faults", action="store_true")
    args = ask.parse_args()
    out, game = args.out.resolve(), args.game.resolve()
    if out.is_relative_to(game):
        sys.exit("결과 폴더는 프로젝트 밖에 둔다")
    raw = out / "raw"
    raw.mkdir(parents=True, exist_ok=True)
    try:
        if not (args.read or args.faults):
            changed, stamp = census.refresh(game, out / "game")
            if changed:
                census.godot(out, out / "log" / "import.log", "godot", "--headless", "--path", out / "game", "--import")
            for m in args.maps:
                census.collect(out, m)
                (raw / f"{m}.stamp").write_text(stamp)
        where = {m: Map(raw, m) for m in args.maps}
        stamp = ", ".join(sorted({(raw / f"{m}.stamp").read_text() for m in args.maps}))
    except (OSError, RuntimeError, ValueError) as error:
        print(f"재지 못함: {error}")
        return 2
    if args.faults:
        return int(any([faults(w) for w in where.values() if w.sheet["burnt"]]))
    maps = {m: measure(w) for m, w in where.items()}
    text = summary(stamp, maps)
    (out / "charcheck.json").write_text(json.dumps({"stamp": stamp, "maps": maps}, ensure_ascii=False, indent=1))
    (out / "summary.md").write_text(text)
    print(text, end="")
    return int(any(r["wrong"] or r["defects"] for r in maps.values()))


if __name__ == "__main__":
    sys.exit(main())
