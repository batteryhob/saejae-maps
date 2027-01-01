"""뿌리의 목을 줄기로 잇는다. 근경 그물(거리 0)의 맨 뒤에 오목한 살을 덧대기만 하고, 먼저 있던 점과 면은 그대로 둔다.

python3 -B tools/woodland/trees/necks.py 폴더 [이름 …]     폴더의 .bin을 고쳐 적는다. 이름은 pine 또는 pine_3

밑동 셰이더는 점마다 땅을 짚어 옮기므로, 면 가운데에 얹은 점은 비탈에서 그 면과 벌어진다. 그래서 살의 윗끝은 줄기의 고리에,
아랫끝은 뿌리의 고리에 이미 있는 점을 그대로 쓰고, 그 사이의 줄은 양옆을 뿌리 속에 조금 묻는다.
"""
import os
import struct
import sys
from multiprocessing import Pool
from pathlib import Path

os.environ.setdefault('OPENBLAS_NUM_THREADS', '1')
import numpy as np  # noqa: E402

import check  # noqa: E402

LINES = 7        # 뿌리의 윗면을 가로지르는 줄. 고리의 점과 그 사이 가운데를 번갈아 지난다
RISE = 1.1       # 아랫끝은 줄기에서 이만큼 나온 첫 고리에 앉는다. 목의 굵기에 견준다
CLIMB = 2.2      # 줄기를 타고 오르는 길이. 목의 굵기에 견준다
SINK = .012      # 양옆을 살에 묻는 깊이(m)
REACH = 1.2      # 밑동으로 치는 높이(m). 여기서 시작하는 굵은 줄기까지 뿌리가 닿는 몸으로 본다
Y = np.array([0., 1., 0.])


def unit(d):
    return d / np.maximum(np.linalg.norm(d, axis=-1, keepdims=True), 1e-9)


class Body:
    """뿌리가 닿는 줄기들. 점 12칸은 자리, 법선, UV, 색이다."""
    def __init__(self, tree):
        rows = np.c_[tree.wood['v'], tree.wood['n'], tree.wood['uv'], tree.wood['c']]
        self.parts, self.rings = [], []
        for tube in tree.limbs:
            if not tube.tube or tube.root or tube.c[0, 1] > REACH or tube.size < .05:
                continue
            tri = rows[tree.order[tree.owner == tube.rank]]
            tri = tri[tri[:, :, 1].min(1) < 1.4 * REACH]
            size = np.linalg.norm(np.cross(tri[:, 1, :3] - tri[:, 0, :3], tri[:, 2, :3] - tri[:, 0, :3]), axis=1)
            self.parts.append(tri[size > 1e-9])
            rings = rows[tube.pick].reshape(-1, tube.wide, 12)
            self.rings += [(len(self.parts) - 1, x) for x in rings[tube.flat] if .15 < x[:, 1].mean() < 1.25 * REACH]

    def near(self, q):
        """(겉까지의 거리. 속이면 음수, 그 자리의 12칸). 여러 줄기가 겹치면 가장 깊이 든 것을 따른다."""
        best = None
        for tri in self.parts:
            gap, spot = nearest(q, tri)
            gap = np.where(check.winding(q, tri[:, :, :3]) > .5, -gap, gap)  # 관은 위아래가 열려 있어 가까운 면의 앞뒤로는 안팎을 가를 수 없다
            best = (gap, spot) if best is None else (np.minimum(gap, best[0]), np.where((gap < best[0])[:, None], spot, best[1]))
        return best

    def perch(self, goal, foot, least):
        """goal에 가장 가까운 고리의 점(12칸). foot보다 least는 높고 다른 줄기 속이 아니어야 한다. 없으면 None이다."""
        found = [(float(np.linalg.norm(x[:3] - goal)), part, tuple(x)) for part, ring in self.rings for x in ring if x[1] > foot[1] + least]
        for _, part, at in sorted(found):
            at = np.array(at)
            others = [x for k, x in enumerate(self.parts) if k != part]
            if not any(check.winding(at[None, :3], x[:, :, :3])[0] > .5 and nearest(at[None, :3], x)[0][0] > .01 for x in others):
                return at
        return None


def nearest(q, tri):
    """점마다 가장 가까운 면까지의 거리와 그 자리에서 세 꼭짓점을 섞은 12칸."""
    gaps, spots = [], []
    a, b, c = tri[:, :, :3].transpose(1, 0, 2)
    flat = unit(np.cross(b - a, c - a))
    for some in np.array_split(q, len(q) // 200 + 1):
        p = some[:, None]
        far = where = None
        for u, w in ((a, b), (b, c), (c, a)):
            d = w - u
            s = np.clip(((p - u) * d).sum(2) / np.maximum((d * d).sum(1), 1e-12), 0., 1.)
            at = u + s[..., None] * d
            off = ((p - at) ** 2).sum(2)
            far, where = (off, at) if far is None else (np.minimum(far, off), np.where((off < far)[..., None], at, where))
        lift = ((p - a) * flat).sum(2)
        at = p - lift[..., None] * flat
        turn = np.stack([(np.cross(w - u, at - u) * flat).sum(2) for u, w in ((a, b), (b, c), (c, a))])
        within = (turn.min(0) >= 0.) | (turn.max(0) <= 0.)
        far, where = np.where(within, lift * lift, far), np.where(within[..., None], at, where)
        k = far.argmin(1)
        i = np.arange(len(some))
        at, near = where[i, k], tri[k]
        part = np.stack([np.linalg.norm(np.cross(near[:, (m + 1) % 3, :3] - at, near[:, (m + 2) % 3, :3] - at), axis=1) for m in range(3)], 1)
        spot = (near * (part / np.maximum(part.sum(1), 1e-12)[:, None])[..., None]).sum(1)
        spot[:, :3], spot[:, 3:6] = at, unit(spot[:, 3:6])
        gaps.append(np.sqrt(far[i, k]))
        spots.append(spot)
    return np.concatenate(gaps), np.concatenate(spots)


def neck(tree, limb, body):
    """뿌리 하나의 목에 댈 살. 줄 × 둘레 × 12칸이다. 둘레의 끝은 처음과 겹쳐 닫힌다. 댈 자리가 없으면 None이다."""
    sides, run = limb.wide - 1, limb.at
    ring = np.c_[tree.wood['v'], tree.wood['n'], tree.wood['uv'], tree.wood['c']][limb.pick].reshape(-1, limb.wide, 12)
    half = np.stack([ring[:, :-1], .5 * (ring[:, :-1] + ring[:, 1:])], 2).reshape(len(ring), 2 * sides, 12)  # 짝수가 고리의 점, 홀수가 그 사이
    gap = body.near(half[..., :3].reshape(-1, 3))[0].reshape(half.shape[:2])
    way = unit(np.gradient(limb.c, axis=0))
    mid = LINES // 2
    for end in range(1, len(ring)):  # 줄기를 온전히 벗어난 고리
        if gap[end].min() <= 0.:
            continue
        top = int(((half[end, :, :3] - limb.c[end]) @ (Y - way[end, 1] * way[end])).argmax())
        pick = np.arange(top - mid, top + mid + 1)
        line = half[:, pick % (2 * sides)]
        # 줄마다 줄기를 뚫고 나오는 데. 고리 사이를 잘게 나누어 찾는다
        s = np.r_[np.concatenate([np.linspace(a, b, 12, endpoint=False) for a, b in zip(run[:end], run[1:end + 1])]), run[end]]
        fine = np.stack([np.stack([np.interp(s, run, line[:, c, a]) for a in range(12)], 1) for c in range(LINES)], 1)
        off = body.near(fine[..., :3].reshape(-1, 3))[0].reshape(fine.shape[:2])
        hit = np.full(LINES, s[0])
        for c in range(LINES):
            deep = np.flatnonzero(off[:, c] < 0.)
            if len(deep):
                i = int(deep[-1])
                hit[c] = s[i] + (s[i + 1] - s[i]) * off[i, c] / (off[i, c] - off[i + 1, c])
        thick = float(np.interp(hit[mid], run, limb.r))
        if run[end] - hit.max() > RISE * thick:
            break
    else:
        return None
    # 아랫끝. 사이의 줄은 가운데 쪽 점으로 모아 뿌리의 점만 쓴다
    snap = np.where(pick % 2 == 0, pick, pick + np.where(np.arange(LINES) < mid, 1, -1)) % (2 * sides)
    low = half[end, snap]
    meet = np.stack([[np.interp(hit[c], s, fine[:, c, a]) for a in range(12)] for c in range(LINES)])
    foot = body.near(meet[:, :3])[1]
    face, away = unit(meet[:, 3:6]), foot[:, 3:6]
    spread = face - (face * away).sum(1)[:, None] * away  # 줄기의 겉에 눕힌 방향
    lean = np.linalg.norm(spread, axis=1)
    full = np.cos(np.linspace(-.5, .5, LINES) * np.pi) ** .8  # 꼭대기 1, 양옆 0
    full[[0, -1]] = 0.
    climb = CLIMB * thick * full * np.clip(lean / .35, 0., 1.)
    goal = body.near(foot[:, :3] + unit(spread) * climb[:, None])[1]
    high = goal.copy()  # 윗끝. 가운데 줄부터 앉히고, 가까이에 앉을 점이 없는 줄은 안쪽 줄의 점을 함께 쓴다
    for c in sorted(range(1, LINES - 1), key=lambda c: abs(c - mid)):
        at = body.perch(goal[c, :3], foot[c], .3 * climb[c])
        if c != mid and (at is None or np.linalg.norm(at[:3] - goal[c, :3]) > 1.2 * climb[c] + .05):
            at = high[c + (1 if c < mid else -1)]
        if at is None:
            return None
        high[c] = at
    for c in (0, LINES - 1):  # 양옆은 줄기 속의 마지막 고리에서 나와 뿌리의 옆을 따라간다
        high[c] = half[np.searchsorted(run, hit[c], 'right') - 1, snap[c]]
        high[c, 6:8] = foot[c, 6:8]
    knee = .5 * (meet[:, :3] + foot[:, :3])
    # 결은 줄기에서 끌어내린다. 껍질의 골은 둘레 한 바퀴에 맞춰 그려지므로 아래로 갈수록 뿌리만큼 촘촘하게 편다.
    # 굵기 값도 뿌리 쪽으로 옅어져, 골이 어긋나는 이음매는 먹이 가장 흐린 아랫끝에 온다
    wrap = lambda u: u - np.round(u - foot[mid, 6])
    grain = wrap(foot[:, 6])
    dense = low[:, 6] - low[mid, 6]
    fan = grain[mid] + np.ptp(dense - np.round(dense)) * np.linspace(-.5, .5, LINES) * (np.sign(grain[-1] - grain[0]) or 1.)
    down = np.ptp(ring[:, 0, 7]) / run[-1] * (run[end] - hit) * (-1. if high[mid, 7] >= foot[mid, 7] else 1.)
    uv = [np.c_[wrap(high[:, 6]), high[:, 7]], np.c_[.5 * (grain + fan), foot[:, 7]], np.c_[fan, foot[:, 7] + down]]
    rows = []
    for t in (0., .30, .62, 1.) if run[end] - hit[mid] < .35 else (0., .25, .5, .75, 1.):
        a, b, c = (1. - t) ** 2, 2. * t * (1. - t), t * t
        n = unit((1. - t) * high[:, 3:6] + t * low[:, 3:6]) if 0. < t < 1. else (high if t == 0. else low)[:, 3:6]
        p = a * high[:, :3] + b * knee + c * low[:, :3] - n * (SINK * (1. - full) ** 2 * (0. < t < 1.))[:, None]
        rows.append(np.c_[p, n, a * uv[0] + b * uv[1] + c * uv[2], (1. - t) * high[:, 8:] + t * low[:, 8:]])
    rows = np.array(rows)
    return np.concatenate([rows, rows[:, :1]], 1)


def fill(file):
    """그물 파일 하나의 뿌리마다 목을 단다. (뿌리의 수, 단 목의 수, 는 삼각형)을 돌려준다."""
    file = Path(file)
    tree = check.Tree(file.parent, file.stem)
    if any(x.neck for x in tree.limbs):
        raise ValueError(f'{file}에는 이미 목이 있다. 새로 지은 그물에만 단다')
    raw = file.read_bytes()
    name, count, total = struct.unpack_from('<III', raw, 4)
    a, b, c = 16 + name, 16 + name + 48 * count, 16 + name + 48 * count + 4 * total
    roots, body = [x for x in tree.limbs if x.root], Body(tree)
    # 면을 감는 쪽은 먼저 있던 그물을 따른다
    facing = lambda p, n, i: np.sign((np.cross(p[i[:, 1]] - p[i[:, 0]], p[i[:, 2]] - p[i[:, 0]]) * n[i].sum(1)).sum(1).sum())
    want = facing(tree.wood['v'], tree.wood['n'], tree.order)
    points, order = np.empty((0, 12)), np.empty((0, 3), int)
    made = [x for x in (neck(tree, limb, body) for limb in roots) if x is not None]
    for rows in made:
        wide, flat = rows.shape[1], rows.reshape(-1, 12)
        quad = np.array([(k, k + wide, k + wide + 1, k + 1) for i in range(len(rows) - 1) for k in range(i * wide, i * wide + wide - 1)])
        tri = quad[:, [0, 1, 2, 0, 2, 3]].reshape(-1, 3)
        if facing(flat[:, :3], flat[:, 3:6], tri) != want:
            tri = tri[:, [0, 2, 1]]
        order, points = np.r_[order, tri + count + len(points)], np.r_[points, flat]
    if made:
        # 이보다 낮으면 접지 검사가 뿌리로 읽고, 높으면 K·L 고사목의 배치 검사(audit/snags.gd)가 가지로 읽는다
        assert np.isfinite(points).all() and points[:, 1].min() > -.1 and points[:, 1].max() < 1.2
        file.write_bytes(raw[:4] + struct.pack('<III', name, count + len(points), total + order.size) + raw[16:b]
                         + points.astype('<f4').tobytes() + raw[b:c] + order.astype('<u4').tobytes() + raw[c:])
    return len(roots), len(made), len(order)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder, names = Path(sys.argv[1]), sys.argv[2:]
    files = [f for f in sorted(folder.glob('*_0_*.bin')) if not names or f.stem.split('_')[0] in names or f.stem.replace('_0_', '_', 1) in names]
    if not files:
        sys.exit(f'{folder}에 근경 그물이 없다')
    with Pool() as pool:
        for file, count in zip(files, pool.imap(fill, files)):
            print(file.stem, '뿌리 %d 목 %d 삼각형 +%d' % count, flush=True)


if __name__ == '__main__':
    main()
