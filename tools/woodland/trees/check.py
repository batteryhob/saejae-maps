"""나무 그물의 조형을 검사한다. build.py가 지은 폴더나 mesh.gd가 뽑은 폴더의 .bin을 읽으므로 어느 도구로 만든 나무든 같은 기준으로 잰다.
여기서는 구운 그물의 이음과 겉모습만 본다. 수형 3·4의 골격과 크기는 굽기 전에 habits/check.py가 본다.

python3 -B tools/woodland/trees/check.py 폴더 [이름 … | --full] [--against 폴더] [--out 폴더]     이름은 pine 또는 pine_3
python3 -B tools/woodland/trees/check.py 폴더 --self-test
걸린 곳이 있으면 1, 입력이 모자라거나 읽지 못해 재지 못한 것이 있으면 2로 끝난다. --against는 같은 이름의 두 그물에서 잎·밑동·크기·삼각형이 얼마나 달라졌는지 적는다.
폴더에 든 것만 잰다. --full을 주면 게임에 싣는 135개가 모두 있을 때만 잰다.
"""
import argparse
import csv
import os
import struct
import sys
from collections import Counter, defaultdict
from concurrent.futures import BrokenExecutor, ProcessPoolExecutor
from functools import partial
from math import cos, degrees, pi, radians, sin
from pathlib import Path

os.environ.setdefault('OPENBLAS_NUM_THREADS', '1')
import numpy as np  # noqa: E402

sys.path.append(str(Path(__file__).resolve().parent))
import hold  # noqa: E402

LOBES = {'pine': (4, 5, 5, 4, 6), 'oak': (5, 6, 5, 5, 4), 'cherry': (5, 4, 5, 4, 5), 'maple': (4, 6, 5, 5, 4), 'gold': (5, 4, 5, 5, 6),
         'zelkova': (4, 4, 4, 5, 6), 'willow': (5, 4, 5, 6, 5), 'hornbeam': (5, 5, 5, 4, 6), 'birch': (5, 4, 5, 4, 5)}  # 수형 0~4의 밑동이 땅에서 벌어지는 갈래
FULL = [f'{kind}_{lod}_{form}' for kind, forms in LOBES.items() for form in range(len(forms)) for lod in range(3)]  # 게임에 싣는 그물
COLUMNS = ('model', 'what', 'value', 'limit', 'radius', 'x', 'y', 'z')  # faults.csv. limit은 보정을 더하기 전의 값이다
UNIT = {'birch': .216}  # 정점 색이 1일 때의 반지름(m). 나머지 수종은 .30이다. 수피 셰이더가 읽는 값과 같다
WHAT = {
    'loose': '가지 밑이 부모에서 떨어졌다', 'girth': '가지 밑이 부모보다 굵다', 'bend': '한 마디에서 심하게 꺾였다',
    'open': '관의 잘린 끝이 드러났다', 'edge': '띠가 옆에서 사라진다', 'crack': '이어진 띠가 어긋났다',
    'drift': '굵은 가지가 근경과 다른 데를 지난다', 'leaf': '잎 뭉치가 가지에서 떨어졌다', 'hair': '가지에 털 같은 잔가지가 남았다', 'shape': '관도 띠도 아닌 조각이다',
    'apart': '밑동에 줄기와 따로 선 조각이 있다', 'torn': '밑동의 면이 끊겼다', 'flare': '밑동이 땅으로 벌어지지 않는다',
    'lobes': '밑동의 갈래가 표의 수와 다르다', 'aim': '밑동의 갈래가 근경과 다른 쪽으로 뻗는다', 'sink': '밑동의 굵기 값이 뿌리로 읽힌다'}
LIMIT = {
    'loose': .012,               # 가지 밑이 부모의 겉에서 떨어져도 되는 거리(m). 관은 제 반지름의 절반을 더한다(slack)
    'girth': 1.25,               # 가지 밑의 굵기. 부모의 그 자리에 견준다
    'bend': (75., 50., 60.),     # 한 마디에서 꺾이는 각도. 가는 가지, 근경의 3 cm 넘는 가지, 중경과 원경의 3 cm 넘는 가지
    'open': (.016, .025, .05),   # 거리마다 이보다 굵은 관의 열린 끝은 다른 가지의 살 속이나 땅속에 있어야 한다(m)
    'bare': .2,                  # 열린 끝의 둘레 가운데 드러나도 되는 몫
    'edge': .45,                 # 옆에서 본 띠의 폭. 제 폭에 견준다
    'crack': .004,               # 이어진 띠의 모서리가 어긋나도 되는 거리(m). 그 자리 반지름의 절반을 더한다
    'drift': (.10, .14),         # 중경과 원경의 굵은 가지가 근경에서 벗어나는 거리(m)
    'leaf': (hold.REACH, .06, .08),  # 거리마다 뭉치의 잎끼리, 또 그 잎과 가지 사이에 벌어져도 되는 틈(m). 중경은 가지의 모가 적어 살이 얇고, 원경은 굽이를 7 cm까지 편다
    'hair': (.009, .0235, .11),  # 이보다 가는 가지(m), 여기까지 굵어도 끝이 앞의 값보다 가늘게 뾰족한 가지(m), 난 데의 굵기에 견주어 이보다 가는 가지는 털로 본다
    'apart': .002,               # 옆줄기가 땅 높이에서 밑동의 윤곽 밖으로 나와도 되는 거리(m)
    'torn': -.10,                # 열린 아랫단의 높이(m). 밑동 셰이더가 깊이 묻힌 점으로 다루는, 땅에서 20 cm 밑보다 낮아야 비탈에서도 드러나지 않는다
    'flare': .004,               # 5 cm 내려갈 때마다 밑동의 반지름이 땅 위 30 cm 안에서는 이만큼 늘고, 그 위에서는 이보다 더 줄지 않는다(m)
    'lobes': .05,                # 땅에서 자른 윤곽이 양옆의 골보다 이만큼 더 나온 데를 갈래로 센다(m)
    'aim': 10.,                  # 중경과 원경의 갈래가 근경의 그 갈래에서 벗어나는 각도
    'sink': .93,                 # 밑동의 굵기 값. 이보다 작으면 밑동 셰이더가 뿌리로 읽어 줄기와 따로 내린다
}
SOIL = .105  # 밑동의 윤곽을 자르는 높이(m). 평지의 땅(.10)에 점의 줄이 놓이므로 그 바로 위다
BASE = 1.4  # 밑동으로 치는 높이(m). 밑동 셰이더가 땅에 맞춰 옮기는 데까지다(rooting.gdshaderinc)
AROUND = np.linspace(0., 2. * pi, 720, endpoint=False)  # 윤곽을 재는 방위
HABIT = 3  # 이 번호부터 habits/build.py가 지은 수형이다. 기준은 같고, 마디마다 끊어 놓은 띠가 있으면 이어서 읽는다(strings)


def load(file):
    """그물 하나의 겉면들. 겉면마다 자리 v, 법선 n, UV uv, 색 c, 삼각형 색인 i."""
    raw, at, out = file.read_bytes(), 4, []
    try:
        for _ in range(struct.unpack_from('<I', raw)[0]):
            length, count, total = struct.unpack_from('<III', raw, at)
            at += 12 + length
            p = np.frombuffer(raw, '<f4', 12 * count, at).reshape(count, 12).astype(np.float64)
            at += 48 * count
            out.append(dict(v=p[:, :3], n=p[:, 3:6], uv=p[:, 6:8], c=p[:, 8:], i=np.frombuffer(raw, '<u4', total, at).astype(np.int64)))
            at += 4 * total
    except (struct.error, ValueError) as fault:
        raise ValueError(f'{file}은 끊겼거나 그물이 아니다') from fault
    if at != len(raw) or len(out) != 2 or not all(len(s['i']) and len(s['i']) % 3 == 0 and s['i'].max() < len(s['v']) and np.isfinite(s['v']).all() for s in out):
        raise ValueError(f'{file}은 줄기와 잎 두 겉면으로 된 그물이 아니다')
    return out


def weave(p, order):
    """조각 하나의 짜임. (한 줄의 점 수, 관 끝을 막은 점의 수)를 돌려준다. 한 줄이 둘이면 띠, 넷부터는 끝 점이 첫 점에 겹친 고리다.
    점의 수만 세면 막은 점이 붙어 짝수가 된 관이 띠로 읽힌다. 삼각형이 그 짜임의 칸을 빠짐없이 메웠을 때만 받아들이고, 겹쳐서 수만 맞춘 것까지 나머지는 None이다."""
    if (np.diff(np.sort(order, axis=1)) == 0).any():  # 한 점을 두 번 쓴 삼각형은 넓이가 없다
        return None
    same = np.flatnonzero(np.linalg.norm(p[2:] - p[0], axis=1) < 2e-5)
    for wide in ([int(same[0]) + 3] if len(same) and same[0] else []) + [2]:
        rows, lid = divmod(len(p), wide)
        if rows < 2 or lid > (wide > 2):
            continue
        row, col = np.divmod(order, wide)
        fan = (order == rows * wide).any(1)  # 막은 점으로 모인 삼각형
        flat = ~fan & (np.ptp(row, axis=1) == 0)  # 막은 점 없이 마지막 고리를 바로 덮은 뚜껑
        side = ~fan & ~flat
        beside = (np.ptp(row[side], axis=1) == 1) & (np.ptp(col[side], axis=1) == 1)
        cell, at, count = np.unique((row.min(1) * wide + col.min(1))[side], return_inverse=True, return_counts=True)
        # 칸의 네 귀(0~3)에서 삼각형이 남긴 귀. 두 삼각형이 칸을 메우면 마주 보는 귀를 남기므로 합이 3이다
        spare = 6 - (2 * (row - row.min(1)[:, None]) + col - col.min(1)[:, None])[side].sum(1)
        rim = np.sort(order[fan], axis=1)[:, :2] - (rows - 1) * wide
        if (beside.all() and len(cell) == (rows - 1) * (wide - 1) and (count == 2).all() and (np.bincount(at, spare) == 3).all()
                and sorted(rim.tolist()) == [[j, j + 1] for j in range(lid * (wide - 1))]
                and sorted(np.sort(col[flat], axis=1).tolist()) in ([], [[0, j, j + 1] for j in range(1, wide - 2)]) and (row[flat] == rows - 1).all()):
            return wide, lid
    return None


def shaft(p, order):
    """줄기와 밑동이 이어진 조각에서 줄기의 고른 관. (점의 수, 짜임)을 돌려준다. 관의 점이 앞에 있고, 줄마다 점의 수가 다른 밑동이 그 뒤를 잇는다."""
    same = np.flatnonzero(np.linalg.norm(p[2:] - p[0], axis=1) < 2e-5)
    wide = int(same[0]) + 3 if len(same) else len(p)
    for size in (x for n in range(len(p) // wide * wide, wide, -wide) for x in (n + 1, n)):
        form = weave(p[:size], order[(order < size).all(1)])
        if form:
            return size, form
    return 0, None


def strings(parts, mesh):
    """마디마다 네 점으로 끊긴 띠를 잇는다. 끊겼어도 세로 UV는 가지 밑의 0에서 끝까지 이어진다. 엇갈려 세운 두 장은 따로 잇는다."""
    out, ends = [], []  # ends: 방금 이은 띠 두 줄의 [차례, 끝의 자리, 끝의 UV]
    for pick, wide, lid, _ in parts:
        if len(pick) == 4:
            c, t = mesh['v'][pick].reshape(2, 2, 3).mean(1), mesh['uv'][pick[::2], 1]
            last = next((e for e in ends if t[0] > 0. and abs(e[2] - t[0]) < 1e-5 and np.linalg.norm(e[1] - c[0]) < 1e-4), None)
            if last:
                out[last[0]] = np.r_[out[last[0]][0], pick], 2, 0, True
                last[1:] = c[1], t[1]
                continue
            ends = ends[-1:] + [[len(out), c[1], t[1]]]
        out.append((pick, wide, lid, False))
    return out


class Limb:
    """그물에서 되찾은 가지 하나. 관이면 고리, 띠면 두 점씩의 줄이다. 관의 끝은 점 하나로 모아 막기도 한다(lid).
    끊긴 띠를 이었으면(joined) 이은 데마다 앞 조각의 끝줄과 뒤 조각의 첫 줄이 나란히 있다."""
    def __init__(self, mesh, pick, wide, lid, joined, unit, girth):
        self.pick = pick = pick[:len(pick) - lid]
        self.tube, self.wide, self.lid, self.joined = wide > 2, wide, lid > 0, joined
        p = mesh['v'][pick]
        self.rows = p.reshape(-1, self.wide, 3)
        self.c = (self.rows[:, :-1] if self.tube else self.rows).mean(1)
        self.r = (mesh['c'][pick, girth] * unit).reshape(-1, self.wide).mean(1)
        uv = mesh['uv'][pick, 1].reshape(-1, self.wide)
        self.flat = np.ptp(uv, axis=1) < 1e-3 if self.tube else np.ones(len(uv), bool)  # 밑에 단 치마의 고리는 세로 자리가 제각각이다
        self.at = np.r_[0., np.cumsum(np.linalg.norm(np.diff(self.c, axis=0), axis=1))]
        self.size = float(self.r[self.flat].max()) if self.flat.any() else float(self.r.max())


class Foot:
    """이음 고리 아래에서 땅으로 퍼지는 밑동. 땅 높이에서 자른 윤곽과 그 한가운데, 거기서 방위마다의 길이, 갈래의 방위. 줄기의 속심을 땅속까지 잇는다."""
    def __init__(self, tri, trunk, unit):
        self.tri, self.outline, self.rank = tri, cut(tri, SOIL), trunk.rank
        self.mid = middle(self.outline)
        self.reach = reach(self.outline, self.mid, AROUND)
        self.crests = crests(self.reach)
        self.c = np.array([[self.mid[0], y, self.mid[1]] for y in (tri[:, :, 1].min(), SOIL)] + [trunk.c[0]])
        self.r = np.array([unit, unit, trunk.r[0]])
        self.at = np.r_[0., np.cumsum(np.linalg.norm(np.diff(self.c, axis=0), axis=1))]


def cut(tri, y):
    """높이 y에서 자른 윤곽. 걸친 삼각형마다 선분 하나(xz)다."""
    up = tri[:, :, 1] >= y
    some = up.any(1) & ~up.all(1)
    tri, up, i = tri[some], up[some], np.arange(some.sum())
    lone = np.where(up.sum(1) == 1, up.argmax(1), up.argmin(1))  # 혼자 다른 쪽에 있는 꼭짓점
    a = tri[i, lone]
    return np.stack([(a + ((y - a[:, 1]) / (b[:, 1] - a[:, 1]))[:, None] * (b - a))[:, [0, 2]] for b in (tri[i, (lone + k) % 3] for k in (1, 2))], 1)


def middle(seg):
    """윤곽의 한가운데. 선분의 길이로 무게를 둔다. 자른 것이 없으면 그물의 원점이다."""
    size = np.linalg.norm(seg[:, 1] - seg[:, 0], axis=1)
    return (seg.mean(1) * size[:, None]).sum(0) / max(size.sum(), 1e-9)


def reach(seg, mid, angle):
    """mid에서 방위마다 윤곽까지의 거리. 겹친 데서는 가장 먼 것이고, 윤곽이 끊긴 쪽은 0이다."""
    cross = lambda p, q: p[..., 0] * q[..., 1] - p[..., 1] * q[..., 0]
    a, d, way = seg[:, 0] - mid, seg[:, 1] - seg[:, 0], np.stack([np.cos(angle), np.sin(angle)], -1)[:, None]
    flat = cross(way, d)
    flat = np.where(np.abs(flat) < 1e-12, 1e-12, flat)
    far, part = cross(a, d) / flat, cross(a, way) / flat
    return np.where((part > -1e-6) & (part < 1. + 1e-6), far, 0.).max(1, initial=0.)


def crests(r):
    """AROUND마다 잰 거리 r에서 양옆의 골보다 솟은 갈래와 그 방위. 꼭대기보다 그만큼 낮은 양쪽의 가운데를 읽어, 점이 마루의 어디에 앉았는지에 흔들리지 않는다."""
    first, rise = int(r.argmin()), LIMIT['lobes']
    ring, out = np.r_[r[first:], r[:first + 1]], []  # 가장 낮은 골에서 한 바퀴
    low, top = ring[0], None
    for i, x in enumerate(ring):
        if top is None:
            low, top = min(low, x), i if x > low + rise else None
        elif x > ring[top]:
            top = i
        elif x < ring[top] - rise:
            left = np.flatnonzero(ring[:top] < ring[top] - rise)[-1]
            out.append(AROUND[(first + (left + i) // 2) % len(r)])
            low, top = x, None
    return np.array(out)


class Lines:
    """가지들의 속심을 이은 선분."""
    def __init__(self, limbs):
        self.a = np.concatenate([x.c[:-1] for x in limbs])
        self.d = np.concatenate([np.diff(x.c, axis=0) for x in limbs])
        self.r = np.concatenate([np.c_[x.r[:-1], x.r[1:]] for x in limbs])
        self.t = np.concatenate([np.c_[x.at[:-1], x.at[1:]] / max(x.at[-1], 1e-9) for x in limbs])
        self.owner = np.concatenate([np.full(len(x.c) - 1, x.rank) for x in limbs])

    def near(self, q):
        """점 하나에서 선분마다 거리, 그 자리의 반지름, 그 가지의 밑에서 잰 몫(0~1)."""
        t = np.clip(((q - self.a) * self.d).sum(1) / np.maximum((self.d * self.d).sum(1), 1e-12), 0., 1.)
        far = np.linalg.norm(q - self.a - t[:, None] * self.d, axis=1)
        mix = lambda x: x[:, 0] * (1 - t) + x[:, 1] * t
        return far, mix(self.r), mix(self.t)


def winding(q, tri):
    """점을 둘러싼 몫. 닫힌 그물의 속이면 1, 밖이면 0이다."""
    out = np.zeros(len(q))
    for k in range(0, len(q), 64):
        a, b, c = (tri[None, :, j] - q[k:k + 64, None] for j in range(3))
        la, lb, lc = (np.linalg.norm(x, axis=2) for x in (a, b, c))
        top = (a * np.cross(b, c)).sum(2)
        low = la * lb * lc + (a * b).sum(2) * lc + (b * c).sum(2) * la + (c * a).sum(2) * lb
        out[k:k + 64] = np.arctan2(top, low).sum(1) / (2. * pi)
    return np.abs(out)


def touch(q, tri):
    """점마다 가장 가까운 삼각형까지의 거리."""
    best = np.full(len(q), np.inf)
    if not len(tri):
        return best
    a, b, c = tri.transpose(1, 0, 2)
    flat = np.cross(b - a, c - a)
    flat /= np.maximum(np.linalg.norm(flat, axis=1), 1e-12)[:, None]
    for u, w in ((a, b), (b, c), (c, a)):
        d = w - u
        t = np.clip(((q[:, None] - u) * d).sum(2) / np.maximum((d * d).sum(1), 1e-12), 0., 1.)
        best = np.minimum(best, np.linalg.norm(q[:, None] - u - t[..., None] * d, axis=2).min(1))
    lift = ((q[:, None] - a) * flat).sum(2)
    at = q[:, None] - lift[..., None] * flat
    turn = np.stack([(np.cross(w - u, at - u) * flat).sum(2) for u, w in ((a, b), (b, c), (c, a))])
    within = (turn.min(0) >= 0.) | (turn.max(0) <= 0.)
    return np.minimum(best, np.where(within, np.abs(lift), np.inf).min(1))


class Tree:
    def __init__(self, folder, name):
        self.name = name
        self.kind, lod, self.form = name.split('_')
        self.lod = int(lod)
        if int(self.form) >= len(LOBES.get(self.kind, ())):
            raise ValueError(f'{name}의 갈래 수가 LOBES에 없다')
        self.wood, self.leaf = load(Path(folder) / f'{name}.bin')
        self.read()

    def read(self):
        mesh = self.wood
        unit, girth = UNIT.get(self.kind, .30), 0 if self.kind in UNIT else 1
        idle = np.setdiff1d(np.arange(len(mesh['v'])), mesh['i'])  # 어느 삼각형도 쓰지 않는 점
        self.order, self.odd = mesh['i'].reshape(-1, 3), [idle] if len(idle) else []
        parts, home = hold.islands(len(mesh['v']), mesh['i']), np.empty(len(mesh['v']), int)
        for k, pick in enumerate(parts):
            home[pick] = k
        mine = home[self.order[:, 0]]
        self.body = parts[mine[0]]  # 첫 삼각형이 든 조각. 줄기와 밑동이 한 그물이다
        size, form = shaft(mesh['v'][self.body], np.searchsorted(self.body, self.order[mine == mine[0]]))
        if not size:
            raise ValueError(f'{self.name}의 첫 삼각형이 줄기에 있지 않다')
        whole = [(self.body[:size], *form, False)]
        for k, (pick, order) in enumerate(zip(parts, np.split(self.order[np.argsort(mine, kind='stable')], np.cumsum(np.bincount(mine, minlength=len(parts)))[:-1]))):
            if k == mine[0] or not len(order):
                continue
            form = weave(mesh['v'][pick], np.searchsorted(pick, order))
            if form:
                whole.append((pick, *form, False))
            else:
                self.odd.append(pick)
        if int(self.form) >= HABIT:
            whole = strings(whole, mesh)
        self.trunk, *rest = (Limb(mesh, *x, unit, girth) for x in whole)
        self.apart = [x for x in rest if x.rows[..., 1].max() < BASE]  # 밑동 높이에서 끝나므로 가지가 아니다
        self.boughs = [x for x in rest if x.rows[..., 1].max() >= BASE]
        self.limbs = [self.trunk] + self.boughs
        if not self.boughs:
            raise ValueError(f'{self.name}에 잴 가지가 없다')
        for k, limb in enumerate(self.limbs):
            limb.rank = k
        home = np.full(len(mesh['v']), -1)
        for limb in self.limbs:
            home[limb.pick] = limb.rank
        home[self.body] = self.trunk.rank
        self.tri, self.owner = mesh['v'][self.order], home[self.order].max(1)  # 끝을 막은 점은 가지에 적혀 있지 않다
        self.foot = Foot(self.tri[self.owner == self.trunk.rank], self.trunk, unit)
        self.lines = Lines(self.limbs + [self.foot])
        self.bases = np.array([x.c[0] for x in self.boughs])

    def parent(self, limb):
        """가지 밑을 품은 다른 가지의 그 자리 반지름과 겉에서 떨어진 거리. 함께 난 형제는 부모로 치지 않는다."""
        far, r, t = self.lines.near(limb.c[0])
        gap, owner = far - r, self.lines.owner
        other = owner != limb.rank
        born = (t < 1e-3) & (owner != self.trunk.rank) & (np.linalg.norm(self.lines.a - limb.c[0], axis=1) < .5 * r + .005)
        for pick in (other & ~born, other):
            held = pick & (gap <= LIMIT['loose'])
            if held.any():
                i = int(np.where(held, r, -1.).argmax())
                return float(r[i]), float(gap[i])
        i = int(np.where(other, gap, np.inf).argmin())
        return float(r[i]), float(gap[i])

    def adrift(self, known):
        """부모를 따라가도 줄기에 닿지 않는 무리마다 맨 앞의 가지와 그 틈. 엇갈린 띠 두 장은 밑이 같아 parent()가 서로를 부모로 읽으므로,
        함께 떨어지면 여기서만 드러난다. 이미 걸린 가지(known)에 달린 것은 다시 적지 않는다."""
        near, owner = [self.lines.near(x.c[0])[:2] for x in self.limbs], self.lines.owner
        hold = [set(owner[far - r <= slack(x)].tolist()) - {x.rank} for x, (far, r) in zip(self.limbs, near)]

        def follow(held):
            while more := {k for k, x in enumerate(hold) if k not in held and x & held}:
                held |= more
            return held
        held, out = follow({self.trunk.rank} | known), []
        for limb in self.limbs:
            if limb.rank not in held:
                far, r = near[limb.rank]
                out.append((limb, float((far - r)[np.isin(owner, list(held))].min())))
                held = follow(held | {limb.rank})
        return out

    def beside(self, limb):
        """밑이 가까운 가지."""
        return [self.boughs[k] for k in np.flatnonzero(np.linalg.norm(self.bases - limb.c[0], axis=1) < .05)]

    # ---- 검사 ----

    def check(self, near=None):
        """걸린 곳마다 한 줄. near는 같은 수형의 근경 그물이다."""
        out = []

        def note(what, at, value, limit, radius=0.):
            out.append(dict(model=self.name, what=what, value=round(float(value), 4), limit=limit, radius=round(float(radius), 4),
                            **{a: round(float(x), 3) for a, x in zip('xyz', at)}))
        for pick in self.odd:
            note('shape', self.wood['v'][pick].mean(0), len(pick), 0)
        self.bends(note)
        self.joints(note)
        self.ribbons(note)
        self.ends(note)
        self.stalks(note)
        self.hairs(note)
        if near is not None:
            self.drift(note, near)
        self.stands(note)
        self.seams(note)
        self.spreads(note)
        self.sinks(note)
        self.lobes(note, near or self)
        return out

    def bends(self, note):
        for limb in self.boughs + [self.trunk]:
            rows = np.flatnonzero(limb.flat)
            way = np.diff(limb.c[rows], axis=0)
            size = np.linalg.norm(way, axis=1)
            keep = size > 1e-4
            way, at = way[keep] / size[keep][:, None], rows[:-1][keep]
            if len(way) < 2:
                continue
            turn = np.degrees(np.arccos(np.clip((way[1:] * way[:-1]).sum(1), -1., 1.)))
            k = int(turn.argmax())
            limit = LIMIT['bend'][1 + (self.lod > 0)] if limb.r[at[k + 1]] > .03 else LIMIT['bend'][0]
            if turn[k] > limit:
                note('bend', limb.c[at[k + 1]], turn[k], limit, limb.size)

    def joints(self, note):
        loose = set()
        for limb in self.boughs:
            wide, gap = self.parent(limb)
            if gap > slack(limb):
                note('loose', limb.c[0], gap, LIMIT['loose'], limb.size)
                loose.add(limb.rank)
            first = int(np.flatnonzero(limb.flat)[0]) if limb.flat.any() else 0
            ratio = limb.r[first] / max(wide, 1e-4)
            if ratio > LIMIT['girth'] and limb.r[first] > (.006, .010, .02)[self.lod]:
                note('girth', limb.c[0], ratio, LIMIT['girth'], limb.size)
        for limb, gap in self.adrift(loose):
            note('loose', limb.c[0], gap, LIMIT['loose'], limb.size)

    def ribbons(self, note):
        for limb in self.boughs:
            if limb.tube:
                continue
            across = limb.rows[:, 1] - limb.rows[:, 0]
            across = across / np.maximum(np.linalg.norm(across, axis=1), 1e-9)[:, None]
            way = np.diff(limb.c, axis=0)
            way /= np.maximum(np.linalg.norm(way, axis=1), 1e-9)[:, None]
            lying = np.abs(way[:, 1]) < cos(radians(30))  # 거의 선 가지는 어느 쪽에서 보아도 한쪽이 얇다
            beside = self.beside(limb)
            if lying.any() and limb.size > .012:
                view = np.cross(way, [0., 1., 0.])
                view /= np.maximum(np.linalg.norm(view, axis=1), 1e-9)[:, None]
                seen = np.zeros(len(way))
                for x in (across[:-1], across[1:]):
                    seen += .5 * np.linalg.norm(x - (x * view).sum(1)[:, None] * view - (x * way).sum(1)[:, None] * way, axis=1)
                seen = np.where(lying, seen, 1.)
                pair = any(o is not limb and not o.tube and len(o.c) == len(limb.c) and np.abs(o.c - limb.c).max() < 1e-4 for o in beside)
                if seen.min() < LIMIT['edge'] and not pair:
                    note('edge', limb.c[int(seen.argmin())], seen.min(), LIMIT['edge'], limb.size)
            if limb.joined:
                off, r = np.linalg.norm(limb.rows[1:-1:2] - limb.rows[2::2], axis=2).max(1), limb.r[2::2]
                k = int((off - .5 * r).argmax())
                if off[k] > LIMIT['crack'] + .5 * r[k]:
                    note('crack', limb.c[2 * k + 2], off[k], LIMIT['crack'], limb.size)
            # 끝에서 곧게 이어지는 띠가 하나뿐이면 모서리까지 맞아야 한다
            ends = [o for o in self.boughs if o is not limb and not o.tube and np.linalg.norm(o.c[-1] - limb.c[0]) < 1e-3]
            ends = [o for o in ends if degrees(np.arccos(np.clip(unit(o.c[-1] - o.c[-2]) @ unit(limb.c[1] - limb.c[0]), -1., 1.))) < 63.]
            if ends and len({tuple(np.round(o.c[1], 4)) for o in beside if np.linalg.norm(o.c[0] - limb.c[0]) < 1e-3}) == 1:
                off = min(np.linalg.norm(o.rows[-1] - x, axis=1).max() for o in ends for x in (limb.rows[0], limb.rows[0][::-1]))
                if off > LIMIT['crack'] + .5 * limb.r[0]:
                    note('crack', limb.c[0], off, LIMIT['crack'], limb.size)

    def ends(self, note):
        """관의 열린 끝. 둘레의 점과 그 사이가 다른 가지의 살이나 땅에 묻혔는지 본다."""
        tubes = np.array([x.tube for x in self.limbs] + [False])[self.owner]  # 가지가 아닌 조각은 주인이 -1이다
        for limb in self.limbs:
            if not limb.tube:
                continue
            for end in (0, -1):
                ring = limb.rows[end]
                size = np.linalg.norm(ring[:-1] - limb.c[end], axis=1).mean()
                if size < LIMIT['open'][self.lod] or ring[:, 1].max() < .05 or (end == 0 and limb is self.trunk):
                    continue
                last = limb.pick[-limb.wide:]
                if end == -1 and (limb.lid or np.isin(self.order[self.owner == limb.rank], last).all(1).any()):
                    continue  # 끝을 막았다
                q = np.concatenate([ring[:-1], .5 * (ring[:-1] + ring[1:])])
                other = self.tri[tubes & (self.owner != limb.rank)]
                outside = winding(q, other) <= .5
                if not outside.any():
                    continue
                beside = other[np.linalg.norm(other.mean(1) - limb.c[end], axis=1) < size + 1.]
                bare = (touch(q[outside], beside) >= .004 + .08 * size).sum() / len(q)
                if bare > LIMIT['bare']:
                    note('open', limb.c[end], bare, LIMIT['bare'], limb.size)

    def stands(self, note):
        """밑동에서 줄기와 따로 선 것. 뿌리든 목이든 받침이든 밑동 높이에서 끝나는 조각은 없어야 하고, 위로 자라는 옆줄기는 밑동의 속을 지나 땅에 든다."""
        for limb in self.apart:
            note('apart', limb.c.mean(0), 1, 0, limb.size)
        for limb in self.boughs:
            seg = cut(self.tri[self.owner == limb.rank], SOIL)
            q = (seg[:, :1] + np.linspace(0., 1., 21)[:, None] * (seg[:, 1:] - seg[:, :1])).reshape(-1, 2)
            arm = q - self.foot.mid
            q = np.insert(q, 1, SOIL, 1)[np.hypot(*arm.T) > reach(self.foot.outline, self.foot.mid, np.arctan2(arm[:, 1], arm[:, 0]))]
            bare = touch(q, self.foot.tri)
            if bare.max(initial=0.) > LIMIT['apart']:
                note('apart', q[bare.argmax()], bare.max(), LIMIT['apart'], limb.size)

    def seams(self, note):
        """줄기와 밑동이 한 장의 면인지 본다. 삼각형 하나만 닿는 모서리는 줄기의 위 끝과 깊이 묻힌 아랫단에만 있어야 한다."""
        p = self.wood['v'][self.body]
        same = (np.abs(p[:, None] - p).max(2) < 2e-5).argmax(1)  # 결이 만나는 솔기에는 같은 자리에 점이 둘이다
        edge = same[np.searchsorted(self.body, self.order[self.owner == self.trunk.rank])][:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
        edge, count = np.unique(np.sort(edge, axis=1), axis=0, return_counts=True)
        top = same[len(self.trunk.pick) - self.trunk.wide:len(self.trunk.pick)]
        bare = edge[(count != 2) & (p[edge, 1].max(1) > LIMIT['torn']) & ~np.isin(edge, top).all(1)]
        if len(bare):
            note('torn', p[bare].mean((0, 1)), len(bare), 0)

    def spreads(self, note):
        """이음 고리에서 땅까지 밑동이 꾸준히 벌어지는지 본다. 단면을 같은 넓이의 원으로 바꾼 반지름이 줄면 목이고, 땅 가까이에서 그대로면 원통이나 턱이다."""
        high, size, (x, z) = np.arange(SOIL, max(self.trunk.c[0, 1], .45), .05)[::-1], [], self.foot.mid
        for y in high:
            seg = cut(self.foot.tri, y)
            size.append(np.sqrt((reach(seg, middle(seg), AROUND) ** 2).mean()))
        grow, least = np.diff(size), np.where(high[1:] < SOIL + .28, 1, -1) * LIMIT['flare']
        k = int((grow - least).argmin())
        if grow[k] < least[k]:
            note('flare', (x, high[k + 1], z), grow[k], float(least[k]), size[k])

    def sinks(self, note):
        """밑동의 굵기 값이 땅 위 25 cm부터 갈래의 끝까지 줄기로 적혔는지 본다."""
        low = self.body[self.wood['v'][self.body, 1] < .35]
        girth = self.wood['c'][low, 0 if self.kind in UNIT else 1]
        if girth.min(initial=1.) < LIMIT['sink']:
            note('sink', self.wood['v'][low[girth.argmin()]], girth.min(), LIMIT['sink'])

    def lobes(self, note, near):
        """갈래의 수를 표에, 방향을 근경에 견준다."""
        (x, z), mine, first, want = self.foot.mid, self.foot.crests, near.foot.crests, LOBES[self.kind][int(self.form)]
        if len(mine) != want:
            note('lobes', (x, SOIL, z), len(mine), want)
        elif len(first) == want:
            off = np.degrees(np.abs((mine[:, None] - first + pi) % (2. * pi) - pi)).min(1)
            if off.max() > LIMIT['aim']:
                note('aim', (x, SOIL, z), off.max(), LIMIT['aim'])

    def stalks(self, note):
        """잎 뭉치마다 제 잎을 딛고 나무에 닿는지 셰이더가 휘는 세 자세에서 잰다(hold.py). 한 뭉치의 잎은 빛깔(G)이 같다.
        자작은 잎마다 빛깔이 달라 뭉치를 가릴 수 없으므로 어느 잎을 딛든 이어진 것으로 본다. 자리는 휘기 전의 것을 적는다."""
        v, limit, told = self.leaf['v'], LIMIT['leaf'][self.lod], set()
        for pose in hold.POSES:
            leaf = hold.Leaf(hold.bent(v, pose), self.leaf['i'], hold.bent(self.wood['v'], pose)[self.order])
            if pose == hold.POSES[0]:
                stem, hue = leaf.stem, self.leaf['c'][[x[0] for x in leaf.parts], 1] * (self.kind != 'birch')
            for some in leaf.adrift(hue, limit):
                if told.isdisjoint(some):  # 한 묶음은 처음 걸린 자세에서 한 번만 적는다
                    note('leaf', stem[some].mean(0), leaf.lift(some, hue), limit)
                told.update(some)

    def hairs(self, note):
        """줄기와 가지의 윤곽 밖으로 털처럼 비어져 나온 잔가지. 먹선을 끊으므로 잎이 앉을 자리만 적고 그리지 않는다(sprig, prune)."""
        thin, slim, share = LIMIT['hair']
        for limb in self.boughs:
            tip, host = float(limb.r[-1]), self.parent(limb)[0]
            if limb.size < thin or limb.size < slim and tip < min(thin, .6 * limb.size):  # 수관을 든 가지는 가늘어도 끝이 뭉툭하다
                note('hair', limb.c[-1], tip, thin, limb.size)
            elif limb.size < share * host:
                note('hair', limb.c[-1], limb.size / host, share, limb.size)

    def drift(self, note, near):
        """굵은 가지의 속심이 근경에서 벗어난 거리. 서로 견준다."""
        limit = LIMIT['drift'][self.lod - 1]
        for a, b, least in ((self, near, .03), (near, self, .045)):
            for limb in a.boughs:
                if limb.size < least or not limb.flat.any():
                    continue
                c = limb.c[limb.flat]
                q = np.concatenate([c, .5 * (c[:-1] + c[1:])])
                far = []
                for x in q:
                    away, r, _ = b.lines.near(x)
                    far.append(float((away - .5 * r).min()))
                k = int(np.argmax(far))
                if far[k] > limit:
                    note('drift', q[k], far[k], limit, limb.size)


def unit(d):
    return d / max(1e-9, float(np.linalg.norm(d)))


def slack(limb):
    """가지 밑이 부모의 겉에서 떨어져도 되는 거리. 관은 밑이 살에 비스듬히 걸치므로 제 가장 굵은 반지름의 절반을 더한다."""
    return LIMIT['loose'] + (.5 * limb.size if limb.tube else 0.)


def compare(new, old):
    """같은 이름의 두 그물이 얼마나 다른가. 밑동은 BASE보다 낮은 줄기다."""
    def base(tree):
        rows = np.c_[tree.wood['v'], tree.wood['n'], tree.wood['c']][tree.body]
        return rows[rows[:, 1] < BASE]
    every = lambda tree: np.concatenate([tree.wood['v'], tree.leaf['v']])
    box = lambda tree: np.r_[every(tree).min(0), every(tree).max(0)]
    a, b = base(new), base(old)
    foot = None
    if len(a) == len(b):
        near = np.array([np.abs(a[:, :3] - x[:3]).max(1).argmin() for x in b])
        foot = (float(np.abs(a[near, :3] - b[:, :3]).max()), float(np.abs(a[near, 3:] - b[:, 3:]).max()))
    leaf = np.linalg.norm(new.leaf['v'] - old.leaf['v'], axis=1) if len(new.leaf['v']) == len(old.leaf['v']) else None
    return dict(model=new.name, base_moved=foot and round(foot[0], 5), base_look=foot and round(foot[1], 4),
                leaf_share=None if leaf is None else round(float((leaf > 1e-3).mean()), 3), leaf_worst=None if leaf is None else round(float(leaf.max()), 3),
                box=round(float(np.abs(box(new) - box(old)).max()), 3),
                wood_before=len(old.order), wood_after=len(new.order), leaf_before=len(old.leaf['i']) // 3, leaf_after=len(new.leaf['i']) // 3)


def one(work, job):
    try:
        return work(job)
    except StopIteration as fault:
        raise ValueError(f'{job}에서 찾던 것이 없어 재지 못했다') from fault


def every(work, jobs):
    """일마다 결과 하나씩. 일하던 프로세스가 죽으면(메모리가 모자랄 때) 기다리지 않고 BrokenExecutor로 멈춘다."""
    with ProcessPoolExecutor() as pool:
        return list(pool.map(partial(one, work), jobs))


def study(job):
    """한 수형의 세 거리. 걸린 곳, 비교본과 달라진 것, 거리마다 센 갈래."""
    folder, against, kind, form = job
    rows, changes, count, near = [], [], [], None
    for lod in range(3):
        name = f'{kind}_{lod}_{form}'
        if not (folder / f'{name}.bin').exists():
            raise FileNotFoundError(f'{name}.bin이 없다')
        tree = Tree(folder, name)
        near = near or tree
        rows += tree.check(near if lod else None)
        count.append(len(tree.foot.crests))
        if against and (against / f'{name}.bin').exists():
            changes.append(compare(tree, Tree(against, name)))
    return rows, changes, count


def short(models):
    """그물 이름들. 세 거리가 모두 들었으면 pine_3처럼 수형으로 줄인다."""
    forms = defaultdict(list)
    for x in models:
        forms['{0}_{2}'.format(*x.split('_'))].append(x)
    return ' '.join(' '.join(has) if len(has) < 3 else form for form, has in sorted(forms.items()))


def save(file, head, rows):
    with open(file, 'w', newline='') as f:
        writer = csv.DictWriter(f, head)
        writer.writeheader()
        writer.writerows(rows)


def report(folder, names=(), against=None, out=None, full=False):
    """검사하고 수종마다 한 줄씩 적는다. 걸린 곳의 수를 돌려준다. 잴 그물이 없으면 None이다.
    full이면 폴더의 그물이 게임에 싣는 것과 꼭 같아야 잰다. out에는 이번에 잰 표만 남긴다."""
    folder, against, out = Path(folder), against and Path(against), out and Path(out)
    if out:  # 재지 못하고 끝나도 지난번 표가 이번 결과로 읽히지 않게 먼저 지운다
        out.mkdir(parents=True, exist_ok=True)
        for file in ('faults.csv', 'changes.csv'):
            (out / file).unlink(missing_ok=True)
    if full:
        here = {f.stem for f in folder.glob('*.bin')}
        lost, more = [x for x in FULL if x not in here], sorted(here - set(FULL))
        if names or lost or more:
            raise ValueError('\n'.join(x for x in (names and '--full은 폴더를 모두 재므로 이름을 고를 수 없다',
                                                   lost and f'{folder}에 없는 그물 {len(lost)}개: {short(lost)}',
                                                   more and f'게임에 싣지 않는 그물 {len(more)}개: ' + ' '.join(more)) if x))
    forms = sorted({(x[0], x[2]) for x in (f.stem.split('_') for f in folder.glob('*_*_*.bin'))})
    lost = [x for x in names if not any(x in (kind, f'{kind}_{form}') for kind, form in forms)]
    if lost:
        raise ValueError(f'{folder}에 그물이 없는 이름: ' + ' '.join(lost))
    jobs = [(folder, against, kind, form) for kind, form in forms if not names or kind in names or f'{kind}_{form}' in names]
    if not jobs:
        return None
    done = every(study, jobs)
    rows, changes = [r for d in done for r in d[0]], [c for d in done for c in d[1]]
    if against and not changes:
        raise ValueError(f'{against}에 견줄 그물이 없다')
    alone = [x for *_, kind, form in jobs for x in (f'{kind}_{lod}_{form}' for lod in range(3)) if against and not (against / f'{x}.bin').exists()]
    for kind in sorted({j[2] for j in jobs}):
        count = Counter(r['what'] for r in rows if r['model'].split('_')[0] == kind)
        print(f'{kind:9}', ', '.join(f'{WHAT[k]} {n}' for k, n in count.most_common()) or '걸린 곳 없음')
    print('밑동의 갈래 근경 %d · 중경 %d · 원경 %d,' % tuple(np.sum([d[2] for d in done], 0)), '표', sum(LOBES[kind][int(form)] for *_, kind, form in jobs))
    if changes:
        moved = [c['model'] for c in changes if c['base_moved'] is None or max(c['base_moved'], c['base_look']) > 5e-3]
        total = [sum(c[f'{a}_{b}'] for c in changes for a in ('wood', 'leaf')) for b in ('before', 'after')]
        print(f'견준 그물 {len(changes)}개. 밑동이 달라진 것 {len(moved)}개', *moved[:9], f'· 삼각형 {total[0]} → {total[1]}')
    if alone:
        print(f'비교본에 없어 견주지 않은 그물 {len(alone)}개: {short(alone)}')
    if out:
        save(out / 'faults.csv', COLUMNS, rows)
        if changes:
            save(out / 'changes.csv', changes[0].keys(), changes)
    print(f'그물 {3 * len(jobs)}개 가운데 {len({r["model"] for r in rows})}개에서 {len(rows)}곳')
    return len(rows)


# ---- 검사의 검사 ----

TRIALS = {'loose': ('oak_0_0', 'zelkova_1_0'), 'girth': ('oak_0_0', 'zelkova_0_1', 'pine_1_2'), 'bend': ('oak_0_0', 'zelkova_0_0', 'birch_1_1'),
          'open': ('oak_0_0', 'zelkova_0_0', 'pine_1_1'), 'edge': ('maple_1_0', 'willow_2_0'), 'crack': ('cherry_1_0', 'oak_2_1'),
          'drift': ('oak_1_0', 'zelkova_1_2', 'pine_2_0', 'birch_2_1'), 'leaf': ('oak_0_0', 'pine_2_0', 'maple_0_1', 'pine_0_2', 'pine_1_2'), 'shape': ('oak_0_0', 'birch_2_0'),
          'hair': ('oak_0_0', 'birch_1_1'),
          'apart': ('oak_0_0', 'zelkova_1_1'), 'torn': ('gold_0_2', 'cherry_1_1', 'oak_2_0'), 'flare': ('pine_0_0', 'maple_1_1'),
          'lobes': ('willow_2_2', 'cherry_0_1'), 'aim': ('hornbeam_1_0', 'zelkova_2_1'), 'sink': ('birch_0_1', 'pine_1_2')}

# 수형 3·4에는 그 그물에만 있는 짜임(엇갈린 두 장, 이은 띠, 관 끝을 막은 점)을 망가뜨리는 시험을 둔다
TRIALS_HABIT = {'loose': ('zelkova_1_3', 'hornbeam_1_3'), 'girth': ('zelkova_1_3', 'hornbeam_1_3'), 'bend': ('hornbeam_1_3', 'zelkova_2_3'),
                'open': ('zelkova_1_4', 'hornbeam_1_3'), 'edge': ('birch_2_3',), 'crack': ('zelkova_1_3', 'zelkova_2_3'),
                'drift': ('zelkova_1_4', 'hornbeam_1_3'), 'leaf': ('birch_0_3', 'oak_1_4', 'zelkova_2_3'), 'shape': ('zelkova_1_3', 'gold_2_4'),
                'hair': ('gold_0_4', 'willow_2_4'),
                'apart': ('oak_0_3', 'birch_1_4'), 'torn': ('gold_0_3', 'zelkova_1_4', 'willow_2_3'), 'flare': ('willow_0_4', 'maple_2_3'),
                'lobes': ('cherry_1_4', 'hornbeam_2_3'), 'aim': ('oak_1_4', 'pine_2_3'), 'sink': ('zelkova_0_4', 'birch_2_3')}


def spoil_habit(tree, what):
    """수형 3·4의 짜임에 결함 하나를 넣는다. 나머지 결함은 spoil()이 넣는다."""
    v, order = tree.wood['v'], tree.wood['i'].reshape(-1, 3)
    lids = [x for x in tree.boughs if x.lid]
    strips = sorted((x for x in tree.boughs if not x.tube), key=lambda x: -x.size)
    side = lambda limb: unit(np.cross(limb.c[-1] - limb.c[0], [0., 1., 0.]))
    if what == 'loose':  # 아무것도 달지 않은 두 장을 함께 옮긴다
        twins = lambda x: [o for o in strips if len(o.c) == len(x.c) and np.abs(o.c - x.c).max() < 1e-4]
        limb = next(x for x in strips if len(twins(x)) == 2 and np.linalg.norm(tree.bases[:, None] - x.c[1:], axis=2).min() > .05)
        for x in twins(limb):
            v[x.pick] += .9 * side(limb) + [0., .9, 0.]
    elif what == 'bend':  # 첫 마디 뒤에서 직각으로 꺾는다
        limb = next(x for x in strips if len(x.c) > 2)
        k = 1 + limb.joined  # 이은 띠는 앞 조각의 끝줄 다음부터다
        v[limb.pick[2 * k:]] = (limb.rows[k:] - limb.c[k:, None] + limb.c[k] + (limb.at[k:] - limb.at[k])[:, None, None] * side(limb)).reshape(-1, 3)
    elif what == 'open':  # 굵은 끝을 막은 삼각형을 모두 걷는다
        limb = next(x for x in lids if x.r[-1] > 1.1 * LIMIT['open'][tree.lod])
        tree.wood['i'] = order[(order != limb.pick[-1] + 1).all(1)].ravel()
    elif what == 'shape':  # 막은 삼각형 하나를 뺀다. 원경에서는 관의 첫 칸에 같은 삼각형을 겹쳐 반을 비운다
        limb = next(iter(lids))
        if tree.lod < 2:
            tree.wood['i'] = np.delete(order, np.flatnonzero((order == limb.pick[-1] + 1).any(1))[0], 0).ravel()
        else:
            first, second = np.flatnonzero(np.isin(order, limb.pick[[0, 1, limb.wide, limb.wide + 1]]).all(1))
            order[second] = order[first]
    else:
        return spoil(tree, what)
    tree.read()


def spoil(tree, what):
    """성한 나무에 결함 하나를 넣는다."""
    v, c = tree.wood['v'], tree.wood['c']
    tubes = sorted((x for x in tree.boughs if x.tube and len(x.c) > 3), key=lambda x: -x.size)
    strips = [x for x in tree.boughs if not x.tube and not any(o is not x and np.linalg.norm(o.c[1] - x.c[1]) < 1e-3 for o in tree.beside(x))]
    side = lambda limb: unit(np.cross(limb.c[-1] - limb.c[0], [0., 1., 0.]))
    if what == 'loose':  # 가지째 옆으로 옮긴다
        v[tubes[-1].pick] += .9 * side(tubes[-1]) + [0., .9, 0.]
    elif what == 'girth':  # 부모의 갑절 굵기로 부풀린다
        limb = next(x for x in tubes if tree.parent(x)[0] < .12)
        grow = 2. * tree.parent(limb)[0] / limb.r[np.flatnonzero(limb.flat)[0]]
        v[limb.pick] = (limb.c[:, None] + grow * (limb.rows - limb.c[:, None])).reshape(-1, 3)
        c[limb.pick] = np.clip(c[limb.pick] * grow, 0., 1.)
    elif what == 'bend':  # 가운데 마디에서 백 도 넘게 꺾는다
        limb = tubes[0]
        k = len(limb.c) // 2
        way = cos(1.9) * unit(limb.c[k] - limb.c[k - 1]) + sin(1.9) * side(limb)
        for i in range(k + 1, len(limb.c)):
            v[limb.pick[i * limb.wide:(i + 1) * limb.wide]] += limb.c[k] + (limb.at[i] - limb.at[k]) * way - limb.c[i]
    elif what == 'open':  # 밑의 고리를 부모 밖으로 뺀다
        v[tubes[0].pick[:tubes[0].wide]] += (.12 + 2. * tubes[0].size) * unit(tubes[0].c[-1] - tubes[0].c[0])
    elif what == 'edge':  # 띠를 눕힌다
        limb = next(x for x in strips if x.size > .015 and np.abs(np.diff(x.c, axis=0)[:, 1]).max() < .5 * np.linalg.norm(np.diff(x.c, axis=0), axis=1).min())
        v[limb.pick] = (limb.c[:, None] + np.array([-1., 1.])[None, :, None] * side(limb) * limb.size).reshape(-1, 3)
    elif what == 'crack':  # 첫 마디 뒤의 조각에서 첫 줄을 넓힌다. 처음부터 이어진 띠는 거기서 끊어 뒤 조각을 만든다
        limb = next(x for x in sorted(tree.boughs, key=lambda x: -x.size) if not x.tube and len(x.c) > 2 and np.linalg.norm(tree.bases - x.c[1], axis=1).min() > 1e-3)
        at = limb.pick[4]
        if not limb.joined:
            tree.wood.update({k: np.insert(tree.wood[k], at, tree.wood[k][at - 2:at], 0) for k in ('v', 'n', 'uv', 'c')})
            after = (tree.owner == limb.rank) & (tree.order.max(1) >= at)
            tree.wood['i'] = (tree.order + 2 * (after[:, None] | (tree.order >= at))).ravel()
        tree.wood['v'][at:at + 2] = limb.c[1] + 4. * (limb.rows[1] - limb.c[1])
    elif what == 'drift':  # 가지 가운데를 옆으로 부풀린다
        v[tubes[0].pick] = (tubes[0].rows + .9 * np.sin(np.linspace(0., pi, len(tubes[0].c)))[:, None, None] * side(tubes[0])).reshape(-1, 3)
    elif what == 'leaf':  # 0·3번은 잎 하나를 9 m, 1·4번은 맨 위의 뭉치를 통째로 1 m 띄우고, 2번은 맨 나중에 놓은 받침을 밑동만 남기고 자른다
        leaf, hue, limb = tree.leaf['v'], tree.leaf['c'][:, 1], tree.boughs[-1]
        if int(tree.form) % 3 == 0:
            leaf[hold.islands(len(leaf), tree.leaf['i'])[0]] += [0., 9., 0.]
        elif int(tree.form) % 3 == 1:
            leaf[hue == hue[leaf[:, 1].argmax()]] += [0., 1., 0.]
        else:
            v[limb.pick] = limb.c[0] + .2 * (v[limb.pick] - limb.c[0])
    elif what == 'hair':  # 가장 가는 가지의 끝을 바늘처럼 깎는다. 수형 3·4는 줄기에서 난 가지 하나를 맹아처럼 줄인다
        habit = int(tree.form) >= HABIT
        limb = max(tree.boughs, key=lambda x: tree.parent(x)[0]) if habit else min(tree.boughs, key=lambda x: x.size)
        thin = np.full(len(limb.c), .1 * tree.parent(limb)[0] / limb.size) if habit else np.linspace(1., .2, len(limb.c))
        v[limb.pick] = (limb.c[:, None] + thin[:, None, None] * (limb.rows - limb.c[:, None])).reshape(-1, 3)
        c[limb.pick] *= np.repeat(thin, limb.wide)[:, None]
    elif what == 'shape':  # 세 점짜리 조각을 더한다
        tree.wood['i'] = np.r_[tree.wood['i'], np.arange(3) + len(v)]
        tree.wood.update({k: np.r_[tree.wood[k], tree.wood[k][:3]] for k in ('v', 'n', 'uv', 'c')})
    else:
        spoil_foot(tree, what)
    tree.read()


def spoil_foot(tree, what):
    """밑동에 결함 하나를 넣는다. 수형이 짝수인지 홀수인지, 어느 거리인지에 따라 다른 것을 넣는다."""
    v, c, foot, trunk, odd = tree.wood['v'], tree.wood['c'], tree.foot, tree.trunk, int(tree.form) % 2
    arm, y = v[tree.body][:, [0, 2]] - foot.mid, v[tree.body, 1]
    far, turn, deep = np.hypot(*arm.T), np.arctan2(arm[:, 1], arm[:, 0]), np.clip((trunk.c[0, 1] - y) / (trunk.c[0, 1] - SOIL), 0., 1.)
    if what == 'apart' and int(tree.form) >= HABIT:  # 땅을 지나는 옆줄기의 아랫도리를 1 m 밀어낸다
        limb = next(x for x in tree.boughs if x.tube and x.c[0, 1] < SOIL)
        v[limb.pick] += np.clip((BASE - v[limb.pick, 1]) / BASE, 0., 1.)[:, None] * [1., 0., 0.]
    elif what == 'apart':  # 줄기의 두 고리를 베껴 짝수는 밑동을 두른 받침, 홀수는 옆에 꽂은 뿌리로 단다
        pick, (x, z) = trunk.pick[:2 * trunk.wide], foot.mid
        size, high, low = (.3, [x, .35, z], [x + .8, -.2, z]) if odd else (1.3, [x, .3, z], [x, -.2, z])
        part = np.searchsorted(pick, tree.order[np.isin(tree.order, pick).all(1)])
        tree.wood.update({k: np.r_[tree.wood[k], tree.wood[k][pick]] for k in ('v', 'n', 'uv', 'c')}, i=np.r_[tree.order, part + len(v)].ravel())
        tree.wood['v'][len(v):] = (np.array([low, high])[:, None] + size * (trunk.rows[0] - trunk.c[0])).reshape(-1, 3)
    elif what == 'torn' and tree.lod == 0:  # 땅에서 한 뼘 위의 삼각형 하나를 뺀다
        tree.wood['i'] = np.delete(tree.order, np.where(tree.owner == trunk.rank, np.abs(tree.tri[:, :, 1].mean(1) - .3), 9.).argmin(), 0).ravel()
    elif what == 'torn' and tree.lod == 1:  # 땅속의 아랫단을 25 cm 끌어올린다
        v[tree.body[y < -.2], 1] += .25
    elif what == 'torn':  # 이음 고리의 점을 베껴 밑동을 줄기에서 떼어 놓는다
        ring, mine, new = trunk.pick[:trunk.wide], ~np.isin(tree.order, trunk.pick).all(1), np.arange(len(v))
        new[ring] = len(v) + np.arange(trunk.wide)
        tree.wood.update({k: np.r_[tree.wood[k], tree.wood[k][ring]] for k in ('v', 'n', 'uv', 'c')}, i=np.where(mine[:, None], new[tree.order], tree.order).ravel())
    elif what == 'sink':  # 갈래의 끝을 뿌리처럼 옅게 적는다
        c[tree.body[(y < .35) & (far > foot.reach.mean())]] *= .8
    else:
        if what == 'flare':  # 짝수는 무릎 높이를 졸라 목을, 홀수는 땅까지 곧은 원통을 만든다
            far = np.minimum(far, foot.reach.min()) if odd else far * (1. - .4 * np.exp(-((y - .25) / .1) ** 2))
        elif what == 'aim':  # 땅으로 내려가며 20도 튼다
            turn = turn + radians(20.) * deep
        else:  # 짝수는 갈래가 없는 고른 치마로 펴고, 홀수는 가장 가까운 두 갈래의 사이를 메워 하나로 뭉친다
            here, gap = np.interp(turn, AROUND, foot.reach, period=2. * pi), np.diff(foot.crests, append=foot.crests[0]) % (2. * pi)
            k = gap.argmin()
            part = (turn - foot.crests[k]) % (2. * pi) / gap[k]
            ends = np.interp(foot.crests[[k, (k + 1) % len(gap)]], AROUND, foot.reach)
            goal = np.where(part < 1., ends[0] + part * (ends[1] - ends[0]), here) if odd else here.mean()
            far = far * (goal / here) ** deep
        v[tree.body, 0], v[tree.body, 2] = np.array(foot.mid)[:, None] + far * np.stack([np.cos(turn), np.sin(turn)])


def trial(job):
    folder, what, name = job
    kind, lod, form = name.split('_')
    tree = Tree(folder, name)
    near = None if lod == '0' else Tree(folder, f'{kind}_0_{form}')
    where = lambda r: (r['what'], r['x'], r['y'], r['z'])
    clean = {where(r) for r in tree.check(near)}
    (spoil_habit if int(form) >= HABIT else spoil)(tree, what)
    return what, name, len(clean), Counter(r['what'] for r in tree.check(near) if where(r) not in clean)


def selftest(folder):
    """성한 나무에 결함을 하나씩 넣어 검사마다 제 결함을 찾는지 본다. 넣기 전에 걸린 곳이 있어도 놓친 것으로 친다.
    폴더에 든 제작 도구마다 제 시험을 모두 치른다. 시험에 쓸 그물이 없으면 오류다."""
    here = {int(f.stem.split('_')[2]) >= HABIT for f in Path(folder).glob('*_*_*.bin')}
    rows = every(trial, [(folder, what, name) for habit, table in ((False, TRIALS), (True, TRIALS_HABIT)) if habit in here for what, names in table.items() for name in names])
    if not rows:
        raise ValueError(f'{folder}에 시험할 그물이 없다')
    missed = 0
    for what, name, clean, found in rows:
        good = not clean and found[what] > 0
        missed += not good
        print('찾음' if good else '놓침', f'{what:6} {name:12}', ', '.join(f'{k} {n}' for k, n in found.items()), f'· 넣기 전에 {clean}곳' if clean else '')
    print(f'결함 {len(rows)}개 가운데 놓친 것 {missed}개')
    return missed


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('folder', type=Path)
    parser.add_argument('names', nargs='*')
    parser.add_argument('--against', type=Path, help='견줄 그물의 폴더. 여기에 없는 그물은 이름을 적고 견주지 않는다')
    parser.add_argument('--out', type=Path, help='faults.csv와 changes.csv를 둘 폴더. 지난번 표는 지운다')
    scope = parser.add_mutually_exclusive_group()
    scope.add_argument('--full', action='store_true', help='게임에 싣는 135개가 모두 있을 때만 잰다')
    scope.add_argument('--self-test', action='store_true', help='성한 나무에 결함을 넣어 검사가 찾는지 본다')
    args = parser.parse_args()
    try:
        if args.self_test:
            return 1 if selftest(args.folder) else 0
        count = report(args.folder, args.names, args.against, args.out, args.full)
    except (OSError, ValueError, BrokenExecutor) as fault:
        print(fault, file=sys.stderr)
        return 2
    if count is None:
        print('잴 그물이 없다', file=sys.stderr)
        return 2
    return 1 if count else 0


if __name__ == '__main__':
    sys.exit(main())
