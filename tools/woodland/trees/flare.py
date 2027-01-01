"""밑동을 짓는다. 줄기의 아랫단이 그대로 벌어져 고르지 않은 굴곡 넷에서 여섯으로 땅에 든다. 모든 수형과 세 거리가 함께 쓴다.

생성기는 뿌리를 그리지 않고 길잡이(spurs, 위에서 본 길의 마디)만 적는다. 두 build.py가 세 거리의 줄기를 다 지은 뒤 spread()를 부르면,
이음 고리 아래를 걷고 그 고리의 점에서 땅속까지 이어지는 면 하나를 단다. 뿌리 관을 줄기에 따로 꽂으면 그 밑으로 줄기의 둥근 밑단이
한 단 더 보여 받침처럼 읽힌다.

- 세로줄마다 이음 고리의 점에서 줄기가 내려오던 방향으로 나와 땅에 닿는 윤곽까지 휘고, 거기서 더 기울어 땅속에서 끝난다.
- 윤곽은 줄기를 따라 난 골에서 등마다 길잡이의 방위로 부푼다. 등의 길이, 양옆의 너비, 휨이 저마다 다르고 한쪽이 길다.
- 세 거리는 같은 식에서 점을 집는다. 방위와 길이가 같고 줄의 수만 다르다.
- 점의 굵기 값은 줄기로 적는다. 밑동 셰이더(rooting.gdshaderinc)가 비탈에서 뿌리처럼 따로 내리지 않고 줄기와 함께 앉힌다.

길이는 m, 방위는 라디안이다. 그물의 점은 12칸(자리 3, 법선 3, UV 2, 색 4)이다.
"""
import zlib
from math import pi, tau

import numpy as np

import hold

SOIL = .10  # 평지에 선 그물에서 땅의 높이. rooting.gdshaderinc의 ROOT_SOIL
COUNT = (4, 6)  # 밑동 하나의 등. 가장 적은 것과 많은 것

# 거리마다 줄의 높이. 0이 이음 고리, 1이 땅, 2가 땅속의 끝이다. 원경은 땅 위의 두 줄을 줄기 쪽에 둔다. 바깥 줄이 벼랑의 턱을 넘어가면
# 거기 걸친 면이 턱에 잠겼다가 벼랑 밑에서 다시 나와 줄기에서 떨어진 조각으로 보인다
ROWS = ((.20, .38, .55, .71, .86, 1., 1.45, 2.), (.34, .68, 1., 2.), (.34, .62, 1., 2.))
TIPS = ((-.5, 0., .5), (-.5, .5), (0.,))  # 거리마다 등의 마루에 세울 세로줄. 등의 너비에 견준 자리다
BETWEEN = (13, 4, 4)  # 거리마다 등 사이에 고루 세울 세로줄의 합. 사이마다 하나는 골을 지난다

# 모양. 높이와 거리는 이음 고리에서 땅까지의 높이(rise)와 이음 고리에서 등의 끝까지의 거리(run)에 견준다
HIGH = 2.3, .42, .9  # 이음 고리가 땅에서 오른 높이. 줄기 허리의 반지름에 견준 몫과 그 한계(m)
VALLEY = 1.14, 1.24  # 골이 땅에 닿는 반지름의 한계. 이음 고리의 반지름에 견준다
SHARE = .50  # 등이 골 너머로 길잡이를 따라가는 몫
LEAN = .16  # 긴 쪽의 등이 길어지고 반대쪽이 짧아지는 몫
SIDE = .225, .16, .33  # 등 한쪽의 너비. 이웃한 등까지의 각에 견준 몫과 그 한계
FIRST = .44, .34  # 줄기를 따라 내려오는 길이. 골과 등에서 rise에 견준다
KNEE = (.06, .34), (.56, .25)  # 발목의 조절점. 골은 (반지름에서 들인 몫, rise에 견준 높이), 등은 run에 견준 (끝에서 들인 거리, 높이)
SINK = .075, .17  # 땅에 닿은 면이 그 기울기로 더 내려가는 길이. 골과 등
END = (.05, -.34), (.22, -.25)  # 땅속의 끝. 골과 등에서 땅에 닿은 데보다 바깥으로 나간 거리와 높이
WIDEN = 2.1, 1.6  # 위로 갈수록 등의 몫을 넓게 펴는 배수. 이음 고리 쪽과 발목 쪽
LIT = .55  # 법선이 줄기의 것에서 제 면의 것으로 다 바뀌는 줄
RELIEF = .17  # 골이 가라앉고 등이 드러나는 명암
TUCK = .002, .01  # 옆줄기가 땅 높이에서 윤곽 밖으로 이만큼 나오면 이만큼 안으로 들인다(m)
PLATE = 7, 2.7  # 소나무 껍질판이 둘레와 세로 결 1에 드는 수. sansu_bark.gdshaderinc와 같다


def unit(d):
    return d / np.maximum(np.linalg.norm(d, axis=-1, keepdims=True), 1e-9)


def wrap(a):
    return (a + pi) % tau - pi


def ease(x):
    x = np.clip(x, 0., 1.)
    return x * x * (3. - 2. * x)


class Loop:
    """고리를 따라 도는 값. 방위마다 매끈하게 읽는다. 첫 값과 끝 값은 같은 자리다."""
    def __init__(self, angle, value):
        n = len(angle) - 1
        place = lambda i: angle[i % n] + tau * (i // n)
        k = np.arange(-1, n + 2)
        self.a, self.v = place(k), value[k % n]
        self.slope = (self.v[2:] - self.v[:-2]) / (self.a[2:] - self.a[:-2])[:, None]

    def at(self, angle):
        a = self.a[1] + (np.asarray(angle) - self.a[1]) % tau
        k = np.clip(np.searchsorted(self.a, a, 'right') - 1, 1, len(self.slope) - 1)
        h = (self.a[k + 1] - self.a[k])[..., None]
        t = (a - self.a[k])[..., None] / h
        return ((2 * t ** 3 - 3 * t ** 2 + 1) * self.v[k] + (t ** 3 - 2 * t ** 2 + t) * h * self.slope[k - 1]
                + (3 * t ** 2 - 2 * t ** 3) * self.v[k + 1] + (t ** 3 - t ** 2) * h * self.slope[k])


def cracks(u, v):
    """소나무 껍질판 사이에 먹이 얹히는 몫(0~1). sansu_bark.gdshaderinc의 ss_plate()와 그 먹선에서 붓결의 흔들림만 뺀 것이다."""
    at = np.stack([u * PLATE[0] + .22 * np.sin(v * 7.3 + 1.7), v * PLATE[1]], -1)
    cell, far = np.floor(at), []
    for n in np.ndindex(3, 3):
        c = cell + n - [1., 1.]
        a = np.stack([c[..., 0] % PLATE[0] + 3., c[..., 1] + 57., c[..., 0] % PLATE[0] + 3.], -1) * [.1031, .1030, .0973] % 1.
        a += (a * (a[..., [1, 2, 0]] + 33.33)).sum(-1, keepdims=True)
        off = c + .5 + .86 * ((a[..., [0, 0]] + a[..., [1, 2]]) * a[..., [2, 1]] % 1. - .5) - at
        far.append(np.r_[np.linalg.norm(off, axis=-1)[None], off[None, ..., 1]])
    far = np.stack(far, -1)
    near = np.argsort(far[0], -1)
    first, second = (np.take_along_axis(far[0], near[..., [k]], -1)[..., 0] for k in (0, 1))
    lip = ease((np.take_along_axis(far[1], near[..., [0]], -1)[..., 0] + .30) / .72)
    wide = .010 + .14 * lip
    return (1. - ease((second - first - wide) / .07)) * ease((.95 * lip - .40) / .60)


def settle(v):
    """소나무의 밑동이 땅에 들 때의 세로 결. 이음 고리의 결 v 아래로 판 하나 안에서, 판의 아랫입술이 둘레에 가장 덜 걸리는 자리다."""
    goal = v - np.arange(.10, .42, .005)
    u = np.linspace(0., 1., 281)[:-1]
    worn = np.array([cracks(u, np.full_like(u, x)).mean() for x in goal])
    worn = np.convolve(np.pad(worn, 3, 'edge'), np.ones(7) / 7, 'valid')  # 결이 조금 어긋나도 걸리지 않게 둘레를 함께 본다
    return float(goal[worn.argmin()])


def tube(rows, part):
    """한 조각의 점 번호를 고리 × 둘레로 나눈 것. 고리의 끝 점은 첫 점에 겹친다. 띠처럼 겹치는 점이 없으면 빈 것이다."""
    same = np.flatnonzero(np.linalg.norm(rows[part[1:64], :3] - rows[part[0], :3], axis=1) < 2e-5)
    wide = int(same[0]) + 2 if len(same) else len(part) + 1
    return part[:len(part) // wide * wide].reshape(-1, wide)


def stem(rows, parts):
    """밑에서 위로 이어지는 줄기의 점 번호. 고리 × 둘레다. 줄기가 갈래에서 끝나고 그 고리를 으뜸 가지가 이어받으면 함께 잇는다."""
    trunk = tube(rows, parts[0])
    wide = trunk.shape[1]
    for part in parts[1:]:
        if len(part) >= 2 * wide and np.abs(rows[part[:wide], :3] - rows[trunk[-1], :3]).max() < 1e-4:
            return np.r_[trunk[:-1], part[:len(part) // wide * wide].reshape(-1, wide)]
    return trunk


class Joint:
    """그물 하나에서 밑동이 이어질 고리. 바라는 높이에 고리가 없으면 위아래 고리 사이를 곧게 나눈다."""
    def __init__(self, rows, parts, height):
        self.pick = stem(rows, parts)
        rings = rows[self.pick]
        y = rings[:, :-1, 1].mean(1)
        near = int(np.abs(y[:-1] - height).argmin())
        self.cut = not (near and abs(y[near] - height) < .08)
        if self.cut:
            self.keep = int(np.searchsorted(y, height))  # 남길 첫 고리
            t = (height - y[self.keep - 1]) / (y[self.keep] - y[self.keep - 1])
            self.ring = (1 - t) * rings[self.keep - 1] + t * rings[self.keep]
            self.ring[:, 3:6] = unit(self.ring[:, 3:6])
        else:
            self.keep, self.ring = near, rings[near]
        above, below = rings[self.keep + (not self.cut)], rings[self.keep - 1]
        self.c = self.ring[:-1, :3].mean(0)
        angle = np.unwrap(np.arctan2(self.ring[:, 2] - self.c[2], self.ring[:, 0] - self.c[0]))
        self.turn = np.sign(angle[-1] - angle[0])  # 고리가 도는 쪽. 방위는 이쪽으로 늘게 센다
        self.angle = self.turn * angle
        self.top = Loop(self.angle, self.ring[:, :3])
        self.lit = Loop(self.angle, self.ring[:, 3:6])
        self.way = Loop(self.angle, unit(unit(self.ring[:, :3] - above[:, :3]) + .6 * unit(below[:, :3] - self.ring[:, :3])))
        self.grain = abs(above[0, 7] - below[0, 7]) / np.linalg.norm((above - below)[:-1, :3].mean(0))  # 1 m에 드는 세로 결
        self.r = float(np.hypot(*(self.ring[:-1, [0, 2]] - self.c[[0, 2]]).T).mean())


class Foot:
    """한 수형의 밑동. 근경의 줄기와 길잡이에서 한 번만 정한다. 각은 이음 고리가 도는 쪽으로 센 방위다."""
    def __init__(self, name, rows, parts, spurs):
        rand = np.random.default_rng(zlib.crc32(name.encode()))
        rings = rows[stem(rows, parts)][:, :-1, :3]
        mid = rings.mean(1)
        y, r = mid[:, 1], np.linalg.norm(rings - mid[:, None], axis=2).mean(1)
        waist = float(np.interp(.45, y, r))
        # 이음 고리의 높이. 굵을수록 높고, 줄기가 여럿으로 갈라져 가늘어지는 데보다는 낮다
        fine = np.linspace(.3, 1.2, 91)
        slim = fine[np.interp(fine, y, r) < .78 * waist]
        high = min(SOIL + np.clip(HIGH[0] * waist, *HIGH[1:]), slim[0] if len(slim) else 9., y[-2])
        self.joint = joint = Joint(rows, parts, high)
        self.height, self.turn = float(joint.c[1]), joint.turn
        self.c = np.array([np.interp(SOIL, y, mid[:, 0]), SOIL, np.interp(SOIL, y, mid[:, 2])])
        self.lean = (joint.c - self.c) * [1., 0., 1.]
        valley = self.valley = float(np.clip(np.interp(SOIL, y, r), VALLEY[0] * joint.r, VALLEY[1] * joint.r))
        n = len(spurs)
        sway = rand.uniform(-1., 1., (n, 4))
        phi, span, curl = [], [], []
        for spur in spurs:
            flat = np.asarray(spur)[:, [0, 2]] - self.c[[0, 2]]
            far, az = np.hypot(*flat.T), np.unwrap(self.turn * np.arctan2(flat[:, 1], flat[:, 0]))
            span.append(far[-1])
            phi.append(np.interp(valley + SHARE * (far[-1] - valley), far, az))
            curl.append(az[-1] - az[1])
        birch = name.startswith('birch') and int(name[-1]) < 3  # 길잡이가 고르게 벌어진 수형은 더 흐트러뜨린다
        phi = np.array(phi) + (.17 * sway[:, 0] if birch else .05 * sway[:, 0])
        order = np.argsort(phi % tau)
        sway, self.phi, span = sway[order], (phi % tau)[order], np.array(span)[order]
        long = self.phi[int(span.argmax())] + .5 * rand.uniform(-1., 1.)  # 길게 벌어지는 쪽
        self.reach = valley + SHARE * (span - valley) * (1. + LEAN * np.cos(self.phi - long) + (.16 if birch else .07) * sway[:, 1])
        self.curl = np.clip(np.array(curl)[order] + .14 * sway[:, 2], -.26, .26)
        self.crest = self.phi - self.curl  # 이음 고리에서 잰 등의 방위
        self.gap = (np.roll(self.crest, -1) - self.crest) % tau
        side = lambda gap, s: np.clip(SIDE[0] * gap, *SIDE[1:]) * (1. + .13 * s)
        self.after, self.before = side(self.gap, sway[:, 3]), side(np.roll(self.gap, 1), -sway[:, 3])
        # 옆모습의 조절점(축에서의 거리, 높이). 골과 등마다 따로 있고 그 사이는 섞는다
        rise, run = self.height - SOIL, self.reach - joint.r
        (low_in, low_up), (high_in, high_up) = KNEE
        self.first = FIRST[0] * rise, FIRST[1] * rise
        self.second = (valley * (1 - low_in), SOIL + low_up * rise), (self.reach - high_in * run, SOIL + high_up * run)
        self.end = (valley + END[0][0], END[0][1]), (self.reach + END[1][0], np.full(n, END[1][1]))
        self.plate = settle(joint.ring[0, 7]) if name.startswith('pine') else None

    def weigh(self, angle, widen=1.):
        """방위마다 (등의 몫 0~1, 등별 무게). widen만큼 등을 넓게 편다."""
        d = wrap(np.asarray(angle)[..., None] - self.crest)
        b = np.exp(-1.5 * (d / (np.where(d < 0., self.before, self.after) * widen)) ** 2)
        total = b.sum(-1)
        return np.minimum(np.cbrt(total), 1.), b / np.maximum(total, 1e-12)[..., None]

    def at(self, angle, t, joint):
        """줄 × 방위의 자리."""
        angle = np.asarray(angle, float)
        curl = (self.weigh(angle, 2.)[1] * self.curl).sum(-1)
        mix = lambda pair, w, m: pair[0] + w * ((m * pair[1]).sum(-1) - pair[0])

        def place(pair, widen, twist):
            w, m = self.weigh(angle, widen)
            a, rho = self.turn * (angle + twist * curl), mix((pair[0][0], pair[1][0]), w, m)
            return np.stack([self.c[0] + rho * np.cos(a), mix((pair[0][1], pair[1][1]), w, m), self.c[2] + rho * np.sin(a)], -1)
        ridge = self.weigh(angle)[0]
        p0 = joint.top.at(angle)
        p1 = p0 + unit(joint.way.at(angle)) * (self.first[0] + self.weigh(angle, WIDEN[0])[0] * (self.first[1] - self.first[0]))[..., None]
        p2 = place(self.second, WIDEN[1], .6) + .33 * self.lean  # 기운 줄기는 이음 고리가 밑동의 축에서 비켜 있다
        p3 = place(((self.valley, SOIL), (self.reach, np.full(len(self.reach), SOIL))), 1., 1.)
        q1 = p3 + unit(p3 - p2) * (SINK[0] + ridge * (SINK[1] - SINK[0]))[..., None]
        q2 = place(self.end, 1., 1.15)
        above = lambda s: (1 - s) ** 3 * p0 + 3 * (1 - s) ** 2 * s * p1 + 3 * (1 - s) * s * s * p2 + s ** 3 * p3
        below = lambda s: (1 - s) ** 2 * p3 + 2 * s * (1 - s) * q1 + s * s * q2
        return np.array([above(s) if s <= 1. else below(s - 1.) for s in t])

    def face(self, angle, t, joint):
        """겉의 법선. 이음 고리에서는 줄기의 법선 그대로이고 내려가며 제 면의 것으로 바뀐다."""
        e, t = 1e-3, np.asarray(t, float)
        around = self.at(angle + e, t, joint) - self.at(angle - e, t, joint)
        down = self.at(angle, t + e, joint) - self.at(angle, np.where(t == 1., 1., np.maximum(t - e, 0.)), joint)
        n = self.turn * unit(np.cross(around, down))
        w = ease(t / LIT)[:, None, None]
        return unit((1. - w) * unit(joint.lit.at(angle)) + w * n)

    def columns(self, lod, joint):
        """세로줄의 방위. 등의 마루를 먼저 세우고, 사이는 땅에 닿는 윤곽의 길이와 꺾임을 고르게 나눈다. 솔기에도 한 줄을 세운다."""
        n, tips = len(self.crest), TIPS[lod]
        tops = [[c + x * (a if x > 0. else b) for x in tips] for c, a, b in zip(self.crest, self.after, self.before)]
        runs = []
        for k in range(n):
            low = tops[k][-1]
            s = low + np.linspace(0., (tops[(k + 1) % n][0] - low) % tau, 97)
            step = np.diff(self.at(s, [1.], joint)[0], axis=0)
            bend = np.abs(np.diff(np.unwrap(np.arctan2(step[:, 2], step[:, 0]))))
            runs.append((s, np.r_[0., np.cumsum(np.linalg.norm(step, axis=1) / self.valley + .45 * (np.r_[bend, 0.] + np.r_[0., bend]))]))
        whole = sum(run[-1] for _, run in runs)
        q = [x for top in tops for x in top]
        for s, run in runs:
            q += np.interp(np.linspace(0., run[-1], max(1, round(BETWEEN[lod] * run[-1] / whole)) + 2)[1:-1], run, s).tolist()
        # 솔기에 가까운 줄을 솔기로 옮긴다. 가까운 줄이 없거나 등의 마루이면 하나를 더한다
        start = joint.angle[0]
        q = (np.array(q) - start) % tau
        off = np.abs(wrap(q))
        k = int(off.argmin())
        if off[k] < (.05 if k < n * len(tips) else .45 * tau / len(q)):
            q = np.delete(q, k)
        return start + np.r_[0., np.sort(q), tau]


def zipper(a, b):
    """방위를 따라 놓인 두 줄 사이를 메우는 삼각형. 줄 a는 0부터, b는 len(a)부터 센다."""
    i, j, out = 0, 0, []
    while i < len(a) - 1 or j < len(b) - 1:
        if j == len(b) - 1 or i < len(a) - 1 and a[i + 1] + a[i] < b[j + 1] + b[j]:
            out.append((i, len(a) + j, i + 1))
            i += 1
        else:
            out.append((i, len(a) + j, len(a) + j + 1))
            j += 1
    return out


def skirt(foot, joint, lod, kind):
    """밑동의 점(줄 × 둘레 × 12칸)과 그 면을 나누는 삼각형. 삼각형의 번호는 이음 고리를 0부터, 밑동을 그다음부터 센다."""
    angle, t = foot.columns(lod, joint), np.array(ROWS[lod])
    p, n = foot.at(angle, t, joint), foot.face(angle, t, joint)
    # 결. 둘레는 줄기의 결에서 땅에 닿는 윤곽의 길이로 옮겨 가고, 세로는 겉을 따라 내려간 길이를 잇는다
    fine = np.linspace(angle[0], angle[-1], 721)
    rim = np.r_[0., np.cumsum(np.linalg.norm(np.diff(foot.at(fine, [1.], joint)[0], axis=0), axis=1))]
    u0 = np.interp(angle, joint.angle, joint.ring[:, 6])
    u1 = joint.ring[0, 6] + np.interp(angle, fine, rim / rim[-1]) * (joint.ring[-1, 6] - joint.ring[0, 6])
    u = u0 + ease(t)[:, None] * (u1 - u0)
    dense = np.linspace(0., 2., 81)
    step = np.linalg.norm(np.diff(foot.at(angle, dense, joint), axis=0), axis=2)
    ridge = foot.weigh(angle, 1.25)[0]
    fall = np.concatenate([np.zeros((1, len(angle))), np.cumsum(step, axis=0)])
    v = np.stack([np.interp(t, dense, fall[:, j]) for j in range(len(angle))], 1) * joint.grain
    if foot.plate is not None:
        # 소나무의 껍질판은 등을 따라 길게 늘여 땅에 넣는다. 판 사이의 먹선이 밑동을 한 바퀴 돌면 한 단 튀어나온 턱처럼 보인다
        most = joint.ring[0, 7] - foot.plate
        v = most * (1. - np.exp(-v / most))
    v = joint.ring[0, 7] - v
    # 색. 굵기 값은 줄기로 읽히게 1로 맺고, 골은 가라앉고 등은 드러난다
    color = np.repeat(np.stack([np.interp(angle, joint.angle, joint.ring[:, 8 + k]) for k in range(4)], 1)[None], len(t), 0)
    fade = ease(t / .45)[:, None]
    if kind == 'birch':
        color[..., :3] += fade[..., None] * (1. - color[..., :3])
    else:
        color[..., 1] += fade * (1. - color[..., 1])
        color[..., 2] += fade * (.52 + RELIEF * (1.6 * ridge - .8) - color[..., 2])
    points = np.concatenate([p, n, u[..., None], v[..., None], color], 2)
    wide, ring = len(angle), len(joint.angle)
    tri = zipper(joint.angle, angle)
    half = .5 * (angle[1:] + angle[:-1])
    for i in range(len(t) - 1):  # 칸은 면의 한가운데에 가까운 대각선으로 나눈다
        mid = foot.at(half, [.5 * (t[i] + t[i + 1])], joint)[0]
        for j in range(wide - 1):
            a = ring + i * wide + j
            b, c, d = a + 1, a + wide + 1, a + wide
            one, two = .5 * (p[i, j] + p[i + 1, j + 1]), .5 * (p[i, j + 1] + p[i + 1, j])
            tri += [(a, d, c), (a, c, b)] if np.linalg.norm(one - mid[j]) <= np.linalg.norm(two - mid[j]) else [(a, d, b), (d, c, b)]
    return points.reshape(-1, 12), np.array(tri)


def beyond(q, rim):
    """점마다 둘레 rim(닫힌 줄)의 밖으로 나온 거리. 둘 다 밑동의 축에서 잰 (x, z)다."""
    cross = lambda a, b: a[..., 0] * b[..., 1] - a[..., 1] * b[..., 0]
    a, side, way = rim[:-1], np.diff(rim, axis=0), unit(q)[..., None, :]
    over = cross(way, side)
    over = np.where(over, over, 1e-12)
    s, far = -cross(way, a) / over, cross(a, side) / over
    return np.linalg.norm(q, axis=-1) - np.where((s >= 0.) & (s <= 1.) & (far > 0.), far, 0.).max(-1)


def tuck(centre, rim, rows, parts):
    """낮은 데서 갈라진 옆줄기는 밑동의 속을 지나 땅에 든다. 땅 높이에서 윤곽(rim) 밖으로 나온 변은 바로 밑 땅속의 점을 당겨 들인다."""
    for part in parts[1:]:
        rings = tube(rows, part)
        k = int((rows[rings][:, :, 1].mean(1) < SOIL).sum())  # 땅 위의 첫 고리
        if not 0 < k < len(rings):
            continue
        low, top = rows[rings[k - 1], :3], rows[rings[k], :3]
        t = np.clip((SOIL - low[:, 1]) / (top[:, 1] - low[:, 1]), 0., .9)[:, None]
        q = ((1. - t) * low + t * top - centre)[:, [0, 2]]
        out = beyond(q[:-1, None] + np.linspace(0., 1., 9)[:, None] * np.diff(q, axis=0)[:, None], (rim - centre)[:, [0, 2]]).max(1)
        if out.max() > TUCK[0]:
            push = np.maximum(np.r_[out, out[0]], np.r_[out[-1], out]) + TUCK[1]
            rows[rings[k - 1][:, None], [0, 2]] -= unit(q) * np.maximum(push, 0.)[:, None] / (1. - t)


def facing(points, order):
    """삼각형이 법선을 따라 감긴 쪽. 1 또는 -1이다."""
    p = points[order]
    return np.sign((np.cross(p[:, 1, :3] - p[:, 0, :3], p[:, 2, :3] - p[:, 0, :3]) * p[:, :, 3:6].sum(1)).sum(1).sum())


def spread(name, woods, spurs):
    """세 거리의 줄기 겉면 (점, 삼각형 색인)마다 밑동을 단 것과 그 밑동(Foot). 땅 위에 있던 점은 옮기지 않는다.
    name은 pine_3이고 난수의 씨가 된다. spurs는 길잡이마다의 마디들이다."""
    assert COUNT[0] <= len(spurs) <= COUNT[1], f'{name}의 길잡이 {len(spurs)}개'
    foot, out = None, []
    for lod, (rows, order) in enumerate(woods):
        # 그물에 적힐 값으로 셈한다. 생성기에서 지으나 구운 그물에서 지으나 같은 밑동이 나온다
        rows, order = np.asarray(rows, np.float32).astype(float), np.asarray(order, int).reshape(-1, 3)
        parts = hold.islands(len(rows), order.ravel())
        foot = foot or Foot(name, rows, parts, spurs)
        joint = foot.joint if lod == 0 else Joint(rows, parts, foot.height)
        fresh, tri = skirt(foot, joint, lod, name.split('_')[0])
        tuck(foot.c, fresh.reshape(len(ROWS[lod]), -1, 12)[ROWS[lod].index(1.), :, :3], rows, parts)
        gone = np.zeros(len(rows), bool)
        gone[joint.pick[:joint.keep]] = True
        kept, wide = order[~gone[order].any(1)], joint.pick.shape[1]
        gone[np.setdiff1d(np.arange(len(rows)), kept)] = True  # 갈래에서 겹쳤던 고리처럼 어느 면도 쓰지 않게 된 점
        lead = joint.ring if joint.cut else np.empty((0, 12))
        new = np.cumsum(~gone) - 1 + len(lead)
        points = np.r_[lead, rows[~gone], fresh]
        want = facing(rows, order[np.isin(order, joint.pick).all(1)])
        ring = np.arange(wide) + (0 if joint.cut else new[joint.pick[joint.keep, 0]])
        some = [np.r_[ring, np.arange(len(fresh)) + len(points) - len(fresh)][tri]]
        if joint.cut:  # 나눈 고리와 그 위의 고리를 잇는다
            a = np.arange(wide - 1)
            b = a + new[joint.pick[joint.keep, 0]]
            some.append(np.r_[np.c_[a, b, b + 1], np.c_[a, b + 1, a + 1]])
        out.append((points, np.concatenate([new[kept]] + [x if facing(points, x) == want else x[:, [0, 2, 1]] for x in some])))
    return out, foot
