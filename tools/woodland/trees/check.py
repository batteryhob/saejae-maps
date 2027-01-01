"""나무 그물의 조형을 검사한다. build.py가 지은 폴더나 mesh.gd가 뽑은 폴더의 .bin을 읽으므로 어느 도구로 만든 나무든 같은 기준으로 잰다.

python3 -B tools/woodland/trees/check.py 폴더 [이름 …] [--against 폴더] [--out 폴더]     이름은 pine 또는 pine_3
python3 -B tools/woodland/trees/check.py 폴더 --self-test
걸린 곳이 있으면 1, 입력이 모자라면 2로 끝난다. --against는 같은 이름의 두 그물에서 잎·밑동·크기·삼각형이 얼마나 달라졌는지 적는다.
"""
import argparse
import csv
import os
import struct
import sys
from collections import Counter, defaultdict
from math import cos, degrees, pi, radians, sin
from multiprocessing import Pool
from pathlib import Path

os.environ.setdefault('OPENBLAS_NUM_THREADS', '1')
import numpy as np  # noqa: E402

UNIT = {'birch': .216}  # 정점 색이 1일 때의 반지름(m). 나머지 수종은 .30이다. 수피 셰이더가 읽는 값과 같다
WHAT = {
    'loose': '가지 밑이 부모에서 떨어졌다', 'girth': '가지 밑이 부모보다 굵다', 'bend': '한 마디에서 심하게 꺾였다',
    'open': '관의 잘린 끝이 드러났다', 'edge': '띠가 옆에서 사라진다', 'crack': '이어진 띠가 어긋났다',
    'drift': '굵은 가지가 근경과 다른 데를 지난다', 'leaf': '잎자루가 가지에서 떨어졌다', 'shape': '관도 띠도 아닌 조각이다'}
LIMIT = {
    'loose': .012,               # 가지 밑이 부모의 겉에서 떨어져도 되는 거리(m)
    'girth': 1.25,               # 가지 밑의 굵기. 부모의 그 자리에 견준다
    'bend': (75., 50., 60.),     # 한 마디에서 꺾이는 각도. 가는 가지, 근경의 3 cm 넘는 가지, 중경과 원경의 3 cm 넘는 가지
    'open': (.016, .025, .05),   # 거리마다 이보다 굵은 관의 열린 끝은 다른 가지의 살 속이나 땅속에 있어야 한다(m)
    'bare': .2,                  # 열린 끝의 둘레 가운데 드러나도 되는 몫
    'edge': .45,                 # 옆에서 본 띠의 폭. 제 폭에 견준다
    'crack': .004,               # 이어진 띠의 모서리가 어긋난 거리(m)
    'drift': (.10, .14),         # 중경과 원경의 굵은 가지가 근경에서 벗어나는 거리(m)
    'leaf': .30,                 # 잎자루가 가지의 겉에서 떨어진 거리(m)
}


def load(file):
    """그물 하나의 겉면들. 겉면마다 자리 v, 법선 n, UV uv, 색 c, 삼각형 색인 i."""
    raw, at, out = file.read_bytes(), 4, []
    for _ in range(struct.unpack_from('<I', raw)[0]):
        length, count, total = struct.unpack_from('<III', raw, at)
        at += 12 + length
        p = np.frombuffer(raw, '<f4', 12 * count, at).reshape(count, 12).astype(np.float64)
        at += 48 * count
        out.append(dict(v=p[:, :3], n=p[:, 3:6], uv=p[:, 6:8], c=p[:, 8:], i=np.frombuffer(raw, '<u4', total, at).astype(np.int64)))
        at += 4 * total
    return out


def islands(points, order):
    """색인으로 이어진 조각. 조각마다 정점 번호를 차례로 돌려준다."""
    first = list(range(points))

    def top(i):
        while first[i] != i:
            first[i] = first[first[i]]
            i = first[i]
        return i
    for a, b, c in order.reshape(-1, 3).tolist():
        a, b, c = top(a), top(b), top(c)
        first[a] = first[b] = first[c] = min(a, b, c)
    out = defaultdict(list)
    for i in range(points):
        out[top(i)].append(i)
    return [np.array(x) for x in out.values()]


class Limb:
    """그물에서 되찾은 가지 하나. 관이면 고리, 띠면 두 점씩의 줄이다. 관의 끝은 점 하나로 모아 막기도 한다(lid)."""
    def __init__(self, mesh, pick, unit, girth):
        p = mesh['v'][pick]
        same = np.flatnonzero(np.linalg.norm(p[2:] - p[0], axis=1) < 2e-5)
        wide = int(same[0]) + 3 if len(same) else 0
        self.tube = wide > 3 and len(pick) % wide < 2
        self.wide = wide if self.tube else 2
        self.lid = self.tube and len(pick) % wide == 1
        self.pick = pick = pick[:len(pick) - self.lid]
        if len(pick) % self.wide:
            self.rows = None
            return
        p = p[:len(pick)]
        self.rows = p.reshape(-1, self.wide, 3)
        self.c = (self.rows[:, :-1] if self.tube else self.rows).mean(1)
        self.r = (mesh['c'][pick, girth] * unit).reshape(-1, self.wide).mean(1)
        uv = mesh['uv'][pick, 1].reshape(-1, self.wide)
        self.flat = np.ptp(uv, axis=1) < 1e-3 if self.tube else np.ones(len(uv), bool)  # 밑에 단 치마의 고리는 세로 자리가 제각각이다
        self.at = np.r_[0., np.cumsum(np.linalg.norm(np.diff(self.c, axis=0), axis=1))]
        self.root = p[:, 1].min() < -.1 and p[:, 1].max() < .9
        self.size = float(self.r[self.flat].max()) if self.flat.any() else float(self.r.max())


class Lines:
    """가지들의 속심을 이은 선분."""
    def __init__(self, limbs):
        self.a = np.concatenate([x.c[:-1] for x in limbs])
        self.d = np.concatenate([np.diff(x.c, axis=0) for x in limbs])
        self.r = np.concatenate([np.c_[x.r[:-1], x.r[1:]] for x in limbs])
        self.t = np.concatenate([np.c_[x.at[:-1], x.at[1:]] / max(x.at[-1], 1e-9) for x in limbs])
        self.owner = np.concatenate([np.full(len(x.c) - 1, k) for k, x in enumerate(limbs)])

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
        self.wood, self.leaf = load(Path(folder) / f'{name}.bin')
        self.read()

    def read(self):
        mesh = self.wood
        unit, girth = UNIT.get(self.kind, .30), 0 if self.kind in UNIT else 1
        parts = [Limb(mesh, p, unit, girth) for p in islands(len(mesh['v']), mesh['i'])]
        self.odd = [x for x in parts if x.rows is None]
        self.limbs = [x for x in parts if x.rows is not None]
        if not self.limbs or 0 not in self.limbs[0].pick:
            raise ValueError(f'{self.name}의 첫 조각이 줄기가 아니다')
        self.trunk = self.limbs[0]
        self.trunk.root = False
        for k, limb in enumerate(self.limbs):
            limb.rank = k
        home = np.full(len(mesh['v']), -1)
        for limb in self.limbs:
            home[limb.pick] = limb.rank
        self.order = mesh['i'].reshape(-1, 3)
        self.tri, self.owner = mesh['v'][self.order], home[self.order].max(1)  # 끝을 막은 점은 가지에 적혀 있지 않다
        self.boughs = [x for x in self.limbs if not x.root and x is not self.trunk]
        self.lines = Lines(self.limbs)
        self.rooted = np.array([x.root for x in self.limbs])
        self.bases = np.array([x.c[0] for x in self.boughs])

    def parent(self, limb):
        """가지 밑을 품은 다른 가지의 그 자리 반지름과 겉에서 떨어진 거리. 함께 난 형제는 부모로 치지 않는다."""
        far, r, t = self.lines.near(limb.c[0])
        gap, owner = far - r, self.lines.owner
        other = (owner != limb.rank) & ~self.rooted[owner]
        born = (t < 1e-3) & (owner != self.trunk.rank) & (np.linalg.norm(self.lines.a - limb.c[0], axis=1) < .5 * r + .005)
        for pick in (other & ~born, other):
            held = pick & (gap <= LIMIT['loose'])
            if held.any():
                i = int(np.where(held, r, -1.).argmax())
                return float(r[i]), float(gap[i])
        i = int(np.where(other, gap, np.inf).argmin())
        return float(r[i]), float(gap[i])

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
        for limb in self.odd:
            note('shape', self.wood['v'][limb.pick].mean(0), len(limb.pick), 0)
        self.bends(note)
        self.joints(note)
        self.ribbons(note)
        self.ends(note)
        self.stalks(note)
        if near is not None:
            self.drift(note, near)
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
        for limb in self.boughs:
            wide, gap = self.parent(limb)
            if gap > LIMIT['loose'] + (.5 * limb.size if limb.tube else 0.):
                note('loose', limb.c[0], gap, LIMIT['loose'], limb.size)
            first = int(np.flatnonzero(limb.flat)[0]) if limb.flat.any() else 0
            ratio = limb.r[first] / max(wide, 1e-4)
            if ratio > LIMIT['girth'] and limb.r[first] > (.006, .010, .02)[self.lod]:
                note('girth', limb.c[0], ratio, LIMIT['girth'], limb.size)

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
            # 끝에서 곧게 이어지는 띠가 하나뿐이면 모서리까지 맞아야 한다
            ends = [o for o in self.boughs if o is not limb and not o.tube and np.linalg.norm(o.c[-1] - limb.c[0]) < 1e-3]
            ends = [o for o in ends if degrees(np.arccos(np.clip(unit(o.c[-1] - o.c[-2]) @ unit(limb.c[1] - limb.c[0]), -1., 1.))) < 63.]
            if ends and len({tuple(np.round(o.c[1], 4)) for o in beside if np.linalg.norm(o.c[0] - limb.c[0]) < 1e-3}) == 1:
                off = min(np.linalg.norm(o.rows[-1] - x, axis=1).max() for o in ends for x in (limb.rows[0], limb.rows[0][::-1]))
                if off > LIMIT['crack'] + .5 * limb.r[0]:
                    note('crack', limb.c[0], off, LIMIT['crack'], limb.size)

    def ends(self, note):
        """관의 열린 끝. 둘레의 점과 그 사이가 다른 가지의 살이나 땅에 묻혔는지 본다."""
        tubes = np.array([x.tube for x in self.limbs])[self.owner]
        for limb in self.limbs:
            if not limb.tube or limb.root:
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

    def stalks(self, note):
        """잎자루. 잎의 조각마다 밑이 가지에 닿는지 본다."""
        v, alpha = self.leaf['v'], self.leaf['c'][:, 3]
        # 솔의 바늘과 바늘받침(A가 절반 아래)은 잎 다발 위에 꽂히므로 빼고 잰다
        for part in islands(len(v), self.leaf['i']):
            if self.kind == 'pine' and alpha[part[0]] <= .5:
                continue
            foot = v[part[:2]].mean(0) if len(part) in (4, 6) else v[part[0]]
            far, r, _ = self.lines.near(foot)
            gap = float((far - r).min())
            if gap > LIMIT['leaf']:
                note('leaf', foot, gap, LIMIT['leaf'])

    def drift(self, note, near):
        """굵은 가지의 속심이 근경에서 벗어난 거리. 서로 견준다."""
        limit = LIMIT['drift'][self.lod - 1]
        for a, b, least in ((self, near, .03), (near, self, .045)):
            keep = ~b.rooted[b.lines.owner]
            for limb in a.boughs:
                if limb.size < least or not limb.flat.any():
                    continue
                c = limb.c[limb.flat]
                q = np.concatenate([c, .5 * (c[:-1] + c[1:])])
                far = []
                for x in q:
                    away, r, _ = b.lines.near(x)
                    far.append(float((away - .5 * r)[keep].min()))
                k = int(np.argmax(far))
                if far[k] > limit:
                    note('drift', q[k], far[k], limit, limb.size)


def unit(d):
    return d / max(1e-9, float(np.linalg.norm(d)))


def compare(new, old):
    """같은 이름의 두 그물이 얼마나 다른가. 밑동은 1.4 m 아래의 줄기와 뿌리다."""
    def base(tree):
        mesh = tree.wood
        rows = np.concatenate([np.c_[mesh['v'], mesh['n'], mesh['c']][x.pick] for x in tree.limbs if x is tree.trunk or x.root])
        return rows[rows[:, 1] < 1.4]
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


def study(job):
    """한 수형의 세 거리."""
    folder, against, kind, form = job
    rows, changes, near = [], [], None
    for lod in range(3):
        name = f'{kind}_{lod}_{form}'
        if not (folder / f'{name}.bin').exists():
            raise FileNotFoundError(f'{name}.bin이 없다')
        tree = Tree(folder, name)
        near = near or tree
        rows += tree.check(near if lod else None)
        if against and (against / f'{name}.bin').exists():
            changes.append(compare(tree, Tree(against, name)))
    return rows, changes


def report(folder, names=(), against=None, out=None):
    """검사하고 수종마다 한 줄씩 적는다. 걸린 곳의 수를 돌려준다. 잴 그물이 없으면 None이다."""
    folder, against = Path(folder), against and Path(against)
    forms = sorted({(x[0], x[2]) for x in (f.stem.split('_') for f in folder.glob('*_*_*.bin'))})
    jobs = [(folder, against, kind, form) for kind, form in forms if not names or kind in names or f'{kind}_{form}' in names]
    if not jobs:
        return None
    with Pool() as pool:
        done = pool.map(study, jobs, chunksize=1)
    rows, changes = [r for d in done for r in d[0]], [c for d in done for c in d[1]]
    for kind in sorted({j[2] for j in jobs}):
        count = Counter(r['what'] for r in rows if r['model'].split('_')[0] == kind)
        print(f'{kind:9}', ', '.join(f'{WHAT[k]} {n}' for k, n in count.most_common()) or '걸린 곳 없음')
    if changes:
        moved = [c['model'] for c in changes if c['base_moved'] is None or max(c['base_moved'], c['base_look']) > 5e-3]
        total = [sum(c[f'{a}_{b}'] for c in changes for a in ('wood', 'leaf')) for b in ('before', 'after')]
        print(f'견준 그물 {len(changes)}개. 밑동이 달라진 것 {len(moved)}개', *moved[:9], f'· 삼각형 {total[0]} → {total[1]}')
    if out:
        out.mkdir(parents=True, exist_ok=True)
        for file, table in (('faults.csv', rows), ('changes.csv', changes)):
            if table:
                with open(out / file, 'w', newline='') as f:
                    writer = csv.DictWriter(f, table[0].keys())
                    writer.writeheader()
                    writer.writerows(table)
    print(f'그물 {3 * len(jobs)}개 가운데 {len({r["model"] for r in rows})}개에서 {len(rows)}곳')
    return len(rows)


# ---- 검사의 검사 ----

TRIALS = {'loose': ('oak_0_0', 'zelkova_1_0'), 'girth': ('oak_0_0', 'zelkova_0_1', 'pine_1_2'), 'bend': ('oak_0_0', 'zelkova_0_0', 'birch_1_1'),
          'open': ('oak_0_0', 'zelkova_0_0', 'pine_1_1'), 'edge': ('maple_1_0', 'willow_1_1'), 'crack': ('cherry_0_0', 'cherry_0_1'),
          'drift': ('oak_1_0', 'zelkova_1_2', 'pine_2_0', 'birch_2_1'), 'leaf': ('oak_0_0', 'pine_2_0'), 'shape': ('oak_0_0', 'birch_2_0')}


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
    elif what == 'crack':  # 이어받은 띠의 첫 줄을 넓힌다
        tips = {tuple(np.round(x.c[-1], 3)): unit(x.c[-1] - x.c[-2]) for x in tree.boughs if not x.tube}
        limb = next(x for x in strips if tips.get(tuple(np.round(x.c[0], 3)), np.zeros(3)) @ unit(x.c[1] - x.c[0]) > .6
                    and sum(np.linalg.norm(o.c[0] - x.c[0]) < 1e-3 for o in tree.beside(x)) == 1)
        v[limb.pick[:2]] = limb.c[0] + 4. * (limb.rows[0] - limb.c[0])
    elif what == 'drift':  # 가지 가운데를 옆으로 부풀린다
        v[tubes[0].pick] = (tubes[0].rows + .9 * np.sin(np.linspace(0., pi, len(tubes[0].c)))[:, None, None] * side(tubes[0])).reshape(-1, 3)
    elif what == 'leaf':
        tree.leaf['v'][:4] += [0., 9., 0.]
    elif what == 'shape':  # 세 점짜리 조각을 더한다
        tree.wood['i'] = np.r_[tree.wood['i'], np.arange(3) + len(v)]
        tree.wood.update({k: np.r_[tree.wood[k], tree.wood[k][:3]] for k in ('v', 'n', 'uv', 'c')})
    tree.read()


def trial(job):
    folder, what, name = job
    kind, lod, form = name.split('_')
    tree = Tree(folder, name)
    near = None if lod == '0' else Tree(folder, f'{kind}_0_{form}')
    where = lambda r: (r['what'], r['x'], r['y'], r['z'])
    clean = {where(r) for r in tree.check(near)}
    spoil(tree, what)
    return what, name, len(clean), Counter(r['what'] for r in tree.check(near) if where(r) not in clean)


def selftest(folder):
    """성한 나무에 결함을 하나씩 넣어 검사마다 제 결함을 찾는지 본다. 넣기 전에 걸린 곳이 있어도 놓친 것으로 친다."""
    with Pool() as pool:
        rows = pool.map(trial, [(folder, what, name) for what, names in TRIALS.items() for name in names], chunksize=1)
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
    parser.add_argument('--against', type=Path, help='견줄 그물의 폴더')
    parser.add_argument('--out', type=Path, help='faults.csv와 changes.csv를 둘 폴더')
    parser.add_argument('--self-test', action='store_true', help='성한 나무에 결함을 넣어 검사가 찾는지 본다')
    args = parser.parse_args()
    try:
        if args.self_test:
            return 1 if selftest(args.folder) else 0
        count = report(args.folder, args.names, args.against, args.out)
    except (FileNotFoundError, ValueError) as fault:
        print(fault, file=sys.stderr)
        return 2
    if count is None:
        print('잴 그물이 없다', file=sys.stderr)
        return 2
    return 1 if count else 0


if __name__ == '__main__':
    sys.exit(main())
