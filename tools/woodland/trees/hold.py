"""잎이 나무에 이어졌는지 잰다. 잎판끼리, 또 잎판과 가지 사이의 가장 가까운 틈을 삼각형으로 재어 어디에도 닿지 않고 뜬 묶음을 찾는다.

두 생성기(wood.py, habits/grow.py)는 이 자로 재어 뜬 뭉치마다 받침 가지를 놓고(props), check.py는 구운 그물에서 다시 잰다(adrift).
조각은 색인으로 이어진 잎 하나다. 길이는 m다.
"""
from collections import defaultdict
from math import cos, radians

import numpy as np

REACH = .05  # 이보다 벌어진 잎은 떠 있다고 본다
ALONE = .35  # 혼자 떨어진 꽃이나 단풍잎 한 송이는 수관에서 여기까지 벌어져도 된다. 흩날리는 바깥 잎으로 보인다
BLUNT = .0105  # 받침 끝의 반지름. 더 가늘면 몇 걸음 밖에서 털이나 끊긴 줄로 보인다
POSES = ('기본', 'leader', 'swept')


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


def bent(v, pose):
    """셰이더가 나무마다 달리 휜 자리. art/d/forest/silhouette.gdshaderinc와 같은 식이다. 점만 옮기므로 잎과 가지가 맞닿았던 면의 가운데에 틈이 생길 수 있다."""
    if pose == POSES[0]:
        return v
    x, y, z = v.T
    high = np.maximum(y - .9, 0.)
    a = np.clip(high / 4.3, 0., 1.)
    a = a * a * (3. - 2. * a)
    turn = a * (1. - a)
    if pose == POSES[1]:
        return np.stack([x * (1. - .185 * a) + .088 * high + 1.14 * turn, y + .099 * high * a, z * (1. - .116 * a) - .083 * high], 1)
    return np.stack([x * (1. + .118 * a) - .132 * high, y - .128 * high * a, z * (1. + .039 * a) + .92 * turn], 1)


# ---- 틈 ----

def dot(a, b):
    return np.einsum('ij,ij->i', a, b)


def segments(p, q, r, s):
    """선분 pq와 rs의 짝마다 가장 가까운 거리의 제곱."""
    d, e, w = q - p, s - r, p - r
    a, b, c, f, g = dot(d, d), dot(d, e), dot(e, e), dot(d, w), dot(e, w)
    deep = a * c - b * b
    t = np.clip(np.where(deep > 1e-14, (b * g - c * f) / np.maximum(deep, 1e-14), 0.), 0., 1.)
    u = np.clip((b * t + g) / np.maximum(c, 1e-14), 0., 1.)
    t = np.clip((b * u - f) / np.maximum(a, 1e-14), 0., 1.)
    gap = w + t[:, None] * d - u[:, None] * e
    return dot(gap, gap)


def apart(a, b):
    """삼각형 짝마다 두 면의 가장 가까운 거리. 서로 뚫으면 0이다."""
    best = np.full(len(a), np.inf)
    for i in range(3):
        for j in range(3):
            best = np.minimum(best, segments(a[:, i], a[:, i - 1], b[:, j], b[:, j - 1]))
    for x, y in ((a, b), (b, a)):  # x의 꼭짓점과 모서리를 y의 면에 견준다
        flat = np.cross(y[:, 1] - y[:, 0], y[:, 2] - y[:, 0])
        flat /= np.maximum(np.linalg.norm(flat, axis=1), 1e-12)[:, None]
        high = np.stack([dot(x[:, k] - y[:, 0], flat) for k in range(3)], 1)
        within = lambda q: np.stack([dot(np.cross(y[:, k] - y[:, k - 1], q - y[:, k - 1]), flat) for k in range(3)]).min(0) >= 0.
        for k in range(3):
            best = np.where(within(x[:, k] - high[:, k, None] * flat), np.minimum(best, high[:, k] ** 2), best)
            p, q = high[:, k], high[:, k - 1]
            through = p * q < 0.
            t = np.where(through, p / np.where(through, p - q, 1.), 0.)
            best = np.where(through & within(x[:, k] + t[:, None] * (x[:, k - 1] - x[:, k])), 0., best)
    return np.sqrt(best)


def sticks(at, r):
    """마디와 반지름으로 적은 가지를 엇갈린 띠 둘의 삼각형으로 바꾼다. 그물을 만들기 전에 잎과의 틈을 잴 때만 쓴다."""
    a, b = np.array(at[:-1]), np.array(at[1:])
    way = (b - a) / np.maximum(np.linalg.norm(b - a, axis=1), 1e-9)[:, None]
    side = np.cross(way, np.where(np.abs(way[:, 1:2]) < .9, [[0., 1., 0.]], [[1., 0., 0.]]))
    side /= np.linalg.norm(side, axis=1)[:, None]
    out = []
    for u in (side, np.cross(way, side)):
        low, high = (u * np.array(x)[:, None] for x in (r[:-1], r[1:]))
        out += [np.stack(x, 1) for x in ((a - low, a + low, b + high), (a - low, b + high, b - high))]
    return np.concatenate(out)


class Leaf:
    """잎 그물의 조각들과 그 잎이 기댈 가지의 삼각형. 가지의 삼각형은 잎 조각 뒤에 하나씩 이어 센다."""
    def __init__(self, v, order, wood):
        order = np.asarray(order).reshape(-1, 3)
        self.parts = islands(len(v), order)
        self.count = len(self.parts)
        self.card = np.array([len(x) in (4, 6) for x in self.parts])  # 그림판. 그물로 빚은 꽃, 단풍잎, 솔의 덩이는 점이 더 많다
        self.stem = np.array([v[x[:2]].mean(0) if flat else v[x[0]] for x, flat in zip(self.parts, self.card)])  # 가지에 닿을 자리
        home = np.empty(len(v), int)
        for k, pick in enumerate(self.parts):
            home[pick] = k
        mine = home[order[:, 0]]
        self.tri = np.concatenate([v[order[np.argsort(mine, kind='stable')]], wood])
        self.size = np.r_[np.bincount(mine, minlength=self.count), np.ones(len(wood), int)]
        self.first = np.cumsum(self.size) - self.size
        self.box = self.tri.min(1), self.tri.max(1)
        self.low, self.high = np.minimum.reduceat(self.box[0], self.first), np.maximum.reduceat(self.box[1], self.first)

    def near(self, some, reach):
        """some의 조각과, 상자가 reach 안에 드는 다른 조각이나 가지의 짝. 조각마다 하나씩 돌아가며 늘어놓는다."""
        a, b = [], []
        for k in np.array_split(some, len(some) // 128 + 1):
            i, j = np.nonzero(((self.low[k][:, None] - reach <= self.high) & (self.high[k][:, None] + reach >= self.low)).all(2))
            a.append(k[i])
            b.append(j)
        a, b = np.concatenate(a), np.concatenate(b)
        once = (a < b) | ~np.isin(b, some)
        a, b = a[once], b[once]
        turn = np.argsort(np.arange(len(a)) - np.searchsorted(a, a), kind='stable')
        return a[turn], b[turn]

    def gaps(self, a, b, reach):
        """조각 짝마다 가장 가까운 틈. reach보다 멀면 inf다."""
        out, load = np.full(len(a), np.inf), np.cumsum(self.size[a] * self.size[b])
        for k in np.split(np.arange(len(a)), np.searchsorted(load, np.arange(1e6, load[-1], 1e6))) if len(a) else ():
            na, nb = self.size[a[k]], self.size[b[k]]
            pair = np.repeat(np.arange(len(k)), na * nb)
            at = np.arange(len(pair)) - (np.cumsum(na * nb) - na * nb)[pair]
            i, j = self.first[a[k]][pair] + at // nb[pair], self.first[b[k]][pair] + at % nb[pair]
            close = ((self.box[0][i] - reach <= self.box[1][j]) & (self.box[1][i] + reach >= self.box[0][j])).all(1)
            np.minimum.at(out, k[pair[close]], apart(self.tri[i[close]], self.tri[j[close]]))
        return np.where(out <= reach, out, np.inf)

    def tie(self, a, b, reach, top=None):
        """틈이 reach 안인 짝을 잇는다. 조각마다 묶음의 번호를 돌려주며 0이면 나무에 이어진 것이다. 이미 이어진 짝은 다시 재지 않는다."""
        top = np.r_[np.arange(1, self.count + 1) if top is None else top, np.zeros(len(self.size) - self.count, int)]
        left = np.arange(len(a))
        while len(left := left[top[a[left]] != top[b[left]]]):
            some, left = left[:2048], left[2048:]
            for k in some[np.isfinite(self.gaps(a[some], b[some], reach))]:
                x, y = sorted((top[a[k]], top[b[k]]))
                if x < y:
                    top[top == y] = x
        return top[:self.count]

    def adrift(self, hue, reach=REACH):
        """떠 있는 묶음마다 조각의 번호들. hue는 조각마다의 빛깔로, 한 뭉치의 잎은 빛깔이 같다.
        그림판이 든 묶음은 이웃 뭉치에 기대지 않고 제 뭉치의 잎만 딛고 나무에 닿아야 한다. 꽃이나 단풍잎만 있는 묶음은 어느 잎에든 닿으면 된다.
        혼자 떨어진 꽃 한 송이는 나무에 이어진 잎에서 ALONE 안이면 된다."""
        a, b = self.near(np.arange(self.count), reach)
        hue = np.r_[hue, np.full(len(self.size) - self.count, np.nan)]
        own = (b >= self.count) | (hue[a] == hue[b])
        top = self.tie(a[own], b[own], reach)
        clump = np.isin(top, top[self.card])
        out = [np.flatnonzero(top == k) for k in np.unique(top[clump & (top > 0)])]
        bare = np.r_[~clump & (top > 0), np.zeros(len(self.size) - self.count, bool)]
        mine = bare[a] | bare[b]
        top = self.tie(a[mine], b[mine], reach, np.where(clump, 0, top))
        a, b = self.near(np.flatnonzero((top > 0) & (np.bincount(top)[top] == 1)), ALONE)
        held = np.r_[top == 0, np.ones(len(self.size) - self.count, bool)][b]
        fine = top[a[held][np.isfinite(self.gaps(a[held], b[held], ALONE))]]
        return out + [np.flatnonzero(top == k) for k in np.setdiff1d(top[top > 0], fine)]

    def lift(self, some, hue):
        """뜬 묶음에서 가장 가까운 제 뭉치의 잎이나 가지까지의 틈. 1 m보다 멀면 inf다."""
        a, b = self.near(some, 1.)
        own = ~np.isin(b, some) & ((b >= self.count) | (np.r_[hue, np.zeros(len(self.size) - self.count)][b] == hue[a]))
        return float(self.gaps(a[own], b[own], 1.).min(initial=np.inf))


# ---- 받침 ----

def spot(at, r, p, stems):
    """가지(마디 at, 반지름 r)에서 받침을 낼 자리와 거기서 자라는 쪽, 받침의 굵기. p에 가장 가까운 자리에서 내되, 잎자루가 모두 그 뒤에 있으면 되꺾이지 않게 앞 마디로 물러난다."""
    a, d = np.array(at[:-1]), np.diff(at, axis=0)
    t = np.clip(((p - a) * d).sum(1) / np.maximum((d * d).sum(1), 1e-12), 0., 1.).round(6)
    i = int(np.linalg.norm(p - a - t[:, None] * d, axis=1).argmin())
    t = t[i]
    while i and ((stems - a[i] - t * d[i]) @ d[i] <= 0.).all():
        i, t = i - 1, 1.
    foot, thick = at[i + int(t)] if t in (0., 1.) else a[i] + t * d[i], r[i] + t * (r[i + 1] - r[i])
    return foot, d[i] / np.linalg.norm(d[i]), .95 * thick if i + t == len(d) else min(.8 * thick, 1.5 * BLUNT)


def toward(foot, way, thick, stems):
    """foot에서 way로 자라던 가지를 가깝고 덜 꺾이는 잎자루까지 휘어 잇는다. 65도 넘게 꺾이는 것은 다른 것이 없을 때만 고른다. (마디, 반지름)"""
    far = np.linalg.norm(stems - foot, axis=1)
    ahead = (stems - foot) @ way / far
    k = int((far * (1.5 - ahead) + 9. * (ahead < cos(radians(65)))).argmin())
    lean, steps = foot + .45 * far[k] * way, (0., .36, .7, 1.)
    return ([foot * (1. - t) ** 2 + lean * 2. * t * (1. - t) + stems[k] * t * t for t in steps],
            [thick + (BLUNT - thick) * t for t in steps])


def props(clumps, v, order):
    """뜬 잎을 받칠 가지들. clumps는 뭉치마다 (제 가지의 마디, 반지름, 뭉치가 달린 자리, 잎 색인의 처음과 끝)이다. 받침마다 (뭉치의 차례, 마디, 반지름)을 돌려준다.
    뭉치의 그림판은 세 자세 모두에서 제 잎을 딛고 제 가지에 닿게 한다. 그러고도 떠 있는 꽃은(adrift) 그 뭉치의 가지에서 따로 받친다."""
    wood = lambda pose, some: np.concatenate([bent(x.reshape(-1, 3), pose).reshape(-1, 3, 3) for x in some])
    grown, out, hue, stems, spare = [[sticks(at, r)] for at, r, *_ in clumps], [], [], [], False

    def grow(k, stems):
        at, r, p = clumps[k][:3]
        out.append((k, *toward(*spot(at, r, p, stems), stems)))
        grown[k].append(sticks(*out[-1][1:]))
    for k, (*_, first, last) in enumerate(clumps):
        mine = order[first:last]
        low, high = mine.min(), mine.max() + 1
        for pose in POSES:
            left = np.inf
            while True:
                leaf = Leaf(bent(v[low:high], pose), mine - low, wood(pose, grown[k]))
                if pose == POSES[0]:
                    stem = leaf.stem
                top = leaf.tie(*leaf.near(np.arange(leaf.count), REACH), REACH)
                loose = leaf.card & (top > 0)
                if not loose.any():
                    break
                if loose.sum() >= left:  # 받침마다 뜬 잎판이 줄지 않으면 이 반복은 끝나지 않는다
                    raise ValueError(f'{k}번째 잎 뭉치가 받침을 놓아도 {pose} 자세에서 {left}장 떠 있다')
                left = loose.sum()
                grow(k, stem[loose])
            spare |= (top > 0).any()
        hue += [k] * leaf.count
        stems.append(stem)
    if spare:
        hue, stems = np.array(hue), np.concatenate(stems)
        for pose in POSES:
            for some in Leaf(bent(v, pose), order, wood(pose, [x for some in grown for x in some])).adrift(hue):
                grow(hue[some[0]], stems[some])
    return out
