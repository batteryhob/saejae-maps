"""줄기와 가지의 공통 조형. 수종 파일이 마디와 굵기를 branch()로 적으면 이음새를 맞춘 뒤 한꺼번에 그물로 만든다.

- 굵기: 가지는 부모보다 가늘고, 끝에 단 가지를 받칠 만큼 끝이 굵다(fit).
- 이음새: 줄기 끝은 가장 곧게 뻗은 가지가 이어받고, 옆 가지의 밑은 부모의 겉을 따라 벌어져 살에 스민다(_seat).
- 가는 가지: 마디가 이어진 띠로 그리고, 띠를 세워 옆에서 보아도 사라지지 않게 한다(_ribbon).
- 잔가지: 잎이 앉을 마디와 굵기만 적고 그리지 않는다(sprig).
- 받침: 잎 뭉치가 제 가지에서 떠 있으면 가지 끝을 뭉치 속까지 한 줄만 이어 준다(prop). 얼마나 떴는지는 hold.py로 잰다.

길이는 m, 각은 라디안이다. lod는 거리 0(근경)·1(중경)·2(원경)다.
"""
from math import cos, pi, sin, sqrt, tau
import struct

import numpy as np

import hold

X, Y, Z = np.eye(3)
FORK = .80  # 옆 가지 밑의 굵기. 부모의 그 자리에 견준 상한
HOLD = .80  # 가지 끝의 굵기. 그 가지의 밑에 견준 상한
SIDE = .86  # 끝에서 갈라진 가지 가운데 이어받지 않는 것의 상한


def v(x, y, z):
    return np.array([x, y, z], dtype=np.float64)


def norm(d):
    return sqrt(float(d @ d))


def unit(d):
    return d / max(1e-10, norm(d))


def clamp(x, low=0., high=1.):
    return min(max(float(x), low), high)


def key(p):
    return tuple(float(x) for x in p)


class Surface:
    """점 12칸(자리 3, 법선 3, UV 2, 색 4)과 삼각형 색인."""
    def __init__(self):
        self.points, self.order = [], []

    def add(self, p, n, u, w, r, g, b, a=1.):
        self.points.append((*p, *n, u, w, clamp(r), clamp(g), clamp(b), clamp(a)))
        return len(self.points) - 1

    def quad(self, a, b, c, d):
        self.order.extend((a, b, c, a, c, d))

    def join(self, other):
        first = len(self.points)
        self.points.extend(other.points)
        self.order.extend(first + i for i in other.order)

    def write(self, file, material):
        points = np.array(self.points, dtype='<f4')
        order = np.array(self.order, dtype='<u4')
        assert np.isfinite(points).all() and order.max() < len(points)
        assert np.abs(np.linalg.norm(points[:, 3:6], axis=1) - 1).max() < 1e-4
        file.write(struct.pack('<III', len(material), len(points), len(order)) + material.encode())
        file.write(points.tobytes() + order.tobytes())


class Skin:
    """이미 만든 가지들의 겉. 점에서 가장 가까운 자리와 그 바깥 방향을 찾는다."""
    def __init__(self, limbs, middle, reach):
        points = [np.array(x.mesh.points) for x in limbs]
        first = np.cumsum([0] + [len(p) for p in points[:-1]])
        points = np.concatenate(points)
        order = np.concatenate([np.array(x.mesh.order).reshape(-1, 3) + k for x, k in zip(limbs, first)])
        p, n = points[:, :3], points[:, 3:6]
        near = np.linalg.norm(p[order] - middle, axis=2).min(1) < reach
        self.p, self.n = p[order[near]], n[order[near]]
        a, b, c = self.p.transpose(1, 0, 2)
        flat = np.cross(b - a, c - a)
        size = np.linalg.norm(flat, axis=1)
        solid = size > 1e-10
        self.p, self.n, flat = self.p[solid], self.n[solid], flat[solid] / size[solid][:, None]
        self.flat = flat * np.sign((flat * self.n.sum(1)).sum(1))[:, None]
        host = limbs[0]
        i = int(((np.array(host.p) - middle) ** 2).sum(1).argmin())
        self.axis = unit(host.p[min(host.last, i + 1)] - host.p[max(0, i - 1)])

    def near(self, q):
        """(겉까지의 거리. 속이면 음수, 겉의 자리, 바깥 방향)."""
        gap, foot, away = [], [], []
        for some in np.array_split(q, max(1, len(q) // 256)):
            a, b, c = (x[None] for x in self.p.transpose(1, 0, 2))
            best, where = None, None
            for u, w in ((a, b), (b, c), (c, a)):
                d = w - u
                t = np.clip(((some[:, None] - u) * d).sum(2) / np.maximum((d * d).sum(2), 1e-12), 0., 1.)
                at = u + d * t[..., None]
                far = ((some[:, None] - at) ** 2).sum(2)
                if best is None:
                    best, where = far, at
                else:
                    less = far < best
                    best, where = np.where(less, far, best), np.where(less[..., None], at, where)
            lift = ((some[:, None] - a) * self.flat[None]).sum(2)
            at = some[:, None] - lift[..., None] * self.flat[None]
            turn = np.stack([(np.cross(w - u, at - u) * self.flat[None]).sum(2) for u, w in ((a, b), (b, c), (c, a))])
            within = (turn.min(0) >= 0.) | (turn.max(0) <= 0.)
            best, where = np.where(within, lift * lift, best), np.where(within[..., None], at, where)
            k = best.argmin(1)
            i = np.arange(len(some))
            spot = where[i, k]
            gap.append(np.sqrt(best[i, k]) * np.where(((some - spot) * self.flat[k]).sum(1) < 0., -1., 1.))
            foot.append(spot)
            # 그 자리의 법선. 세 꼭짓점의 법선을 넓이로 섞는다
            p = self.p[k]
            area = np.stack([np.linalg.norm(np.cross(p[:, (m + 1) % 3] - spot, p[:, (m + 2) % 3] - spot), axis=1) for m in range(3)], 1)
            n = (self.n[k] * (area / np.maximum(area.sum(1), 1e-12)[:, None])[..., None]).sum(1)
            away.append(n / np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None])
        return np.concatenate(gap), np.concatenate(foot), np.concatenate(away)


class Limb:
    """가지 하나. size는 수종 파일이 적은 본디 굵기다. 거리마다 그리는 방법은 이것으로 고른다."""
    def __init__(self, points, radii, root, drawn):
        assert len(points) == len(radii)
        self.p = [np.asarray(p, dtype=np.float64) for p in points]
        self.r = [float(r) for r in radii]
        self.root, self.drawn, self.size = root, drawn, max(self.r)
        self.host, self.knot = None, 0  # 부모 가지와 그 마디
        self.kids = []
        self.lead, self.leads = None, False  # lead: 끝을 이어받은 가지. leads: 부모의 끝을 이어받았다
        self.next = None  # 그 가운데 그리는 것. 끝을 이어받은 것이 잔가지면 비고, 받침을 놓으면 받침이다
        self.phase, self.start = 0., 0.
        self.rings = self.tail = self.up = None
        self.mesh = Surface()

    @property
    def last(self):
        return len(self.p) - 1


class Wood:
    """한 그루의 나무 겉면. 수종마다 spin, style, sides, aim, turn, course, skin, dot, thread와 아래 값을 정한다."""
    COLLAR = (.040, .085, 9.)  # 거리마다 밑에 치마를 다는 가지의 최소 굵기(m)
    SKIRT = (.65, .50)  # 치마가 가지를 따라 오르는 길이와 부모를 따라 번지는 길이. 가지 밑의 굵기에 견준다
    LID = (.010, .024, .05)  # 거리마다 이보다 굵게 끝나는 관은 끝을 막는다(m)
    BROAD = 1.  # 띠의 폭. 굵기에 견준다
    TILT = .6  # 띠를 세운 데서 눕힌 각도. 밑에서 올려다볼 때의 폭이다
    ROUND = .75  # 띠의 법선이 위아래로 벌어진 몫. 윗가장자리는 빛과 눈을 받고 아랫가장자리는 그늘진다
    LOOSE = .07  # 가장 먼 그물에서 펴도 되는 굽이(m)

    def __init__(self, lod):
        self.lod = lod
        self.limbs = []
        self.seat = {}  # 마디의 자리 → (가지, 마디 번호)
        self.load = {}  # 그 자리의 잎과 잔가지가 바라는 굵기
        self.clumps = []  # 잎 뭉치마다 (든 가지, 달린 마디, 잎 색인의 처음과 끝)
        self.wood = Surface()

    # ---- 적기 ----

    def branch(self, points, radii, root=False, drawn=True):
        """가지 하나를 적는다. 첫 점은 이미 적은 가지의 마디여야 한다. 뿌리는 줄기와 떨어진 관이다."""
        limb = Limb(points, radii, root, drawn)
        if self.limbs and not root:
            limb.host, limb.knot = self.seat[key(points[0])]
            limb.host.kids.append(limb)
        else:
            self.seat.setdefault(key(points[0]), (limb, 0))
        if not root:
            for i, p in enumerate(limb.p[1:], 1):
                self.seat[key(p)] = (limb, i)
        limb.phase = self.spin(limb)
        self.limbs.append(limb)
        return points

    def sprig(self, points, radii):
        """잎 다발 속의 잔가지. 잎이 앉을 마디와, 다발을 든 가지 끝의 굵기와 방향을 정할 뿐 그리지 않는다.
        화면에서 한 점보다 가늘어 가지 끝의 털이나 끊긴 줄로 보이고, 굵은 가지에 두른 먹선도 그 자리에서 끊는다."""
        return self.branch(points, radii, drawn=False)

    def clump(self, lay, foot, *rest):
        """가지의 마디 foot에 잎 한 뭉치를 단다(lay). 어느 잎이 어느 가지의 것인지 적어 두어 뜬 뭉치를 받칠 때 쓴다."""
        first = len(self.leaf.order)
        lay(foot, *rest)
        self.clumps.append((*self.seat[key(foot)], first, len(self.leaf.order)))

    def prop(self):
        """제 가지에 닿지 않는 잎 뭉치를 받친다. 가지가 자라던 쪽으로 이어져 잎자루가 모인 자리에서 뭉툭하게 끝난다."""
        leaf = np.array(self.leaf.points)[:, :3], np.array(self.leaf.order)
        for k, points, radii in hold.props([(x.p, x.r, x.p[knot], *span) for x, knot, *span in self.clumps], *leaf):
            self.branch(points, radii)
            limb = self.limbs[-1]
            if limb.knot == limb.host.last and not limb.host.next:
                limb.host.next, limb.leads = limb, True

    # ---- 굵기 ----

    def fit(self):
        for limb in reversed(self.limbs):
            if limb.root:
                continue
            need = max([self.load.get(key(limb.p[-1]), 0.)] + [k.r[0] for k in limb.kids if k.knot == limb.last])
            if need <= limb.r[-1]:
                continue
            # 가는 가지가 굵은 다발을 들고 있으면 밑부터 굵힌다
            most = .9 * FORK * limb.host.r[limb.knot] if limb.host else 9.
            base = max(limb.r[0], min(need / HOLD, most))
            tip = min(need, HOLD * base)
            for i in range(limb.last + 1):
                left = limb.last - i
                limb.r[i] = max(limb.r[i], min(tip * (1. + .22 * left), tip + (base - tip) * left / limb.last))
        for limb in self.limbs:
            ends = [k for k in limb.kids if k.knot == limb.last]
            way = unit(limb.p[-1] - limb.p[-2])
            if ends:
                heir = max(ends, key=lambda k: k.r[0] * (.25 + max(0., unit(k.p[1] - k.p[0]) @ way)))
                # 끝에 하나만 달렸으면 많이 꺾여도 이어받는다
                if unit(heir.p[1] - heir.p[0]) @ way > (.4 if len(ends) > 1 else .1):
                    limb.lead, limb.next, heir.leads = heir, heir if heir.drawn else None, True
            for k in limb.kids:
                here = limb.r[k.knot]
                cap = here if k.leads else here * (SIDE if k.knot == limb.last else FORK)
                if k.leads:
                    k.r[0] = here
                k.r = [min(r, cap * (1. - .2 * i / k.last)) for i, r in enumerate(k.r)]

    # ---- 그물 ----

    def build(self):
        self.fit()
        if self.lod < 2:  # 원경의 잎판은 모두 가지 끝에서 난다
            self.prop()
        for limb in self.limbs:
            limb.style = self.style(limb)  # 'tube', 띠의 장수, 또는 0. 그리지 않는 잔가지도 정해 둔다. 그것이 이어받은 가지의 끝은 그쪽으로 눕는다
        done = set()
        for limb in self.limbs:
            # 옆 가지는 부모와 부모를 이어받은 가지의 겉에 앉으므로 그 둘을 먼저 만든다
            for x in (limb.host and limb.host.next, limb):
                if x and x.drawn and id(x) not in done:
                    done.add(id(x))
                    if x.style == 'tube':
                        self._tube(x)
                    elif x.style:
                        self._ribbon(x)
        for limb in self.limbs:
            self.wood.join(limb.mesh)

    def path(self, limb):
        """그릴 마디. 가장 먼 그물에서는 굽이가 작은 마디를 뺀다. 밑동은 남긴다."""
        if self.lod < 2 or limb.root:
            return limb.p, limb.r
        # 가지가 난 마디는 남긴다. 부모가 굵으면 굽이를 펴도 가지 밑이 살 속에 있으므로 뺄 수 있다
        held = {k.knot for k in limb.kids if k.style and limb.r[k.knot] < 1.3 * self.LOOSE} | {0, limb.last}
        if not limb.host:
            held |= {i for i in range(len(limb.p)) if limb.p[max(0, i - 1)][1] < 1.5}  # 밑동의 고리는 누운 각도까지 그대로 둔다
        keep = sorted(held)
        while True:
            far = []
            for a, b in zip(keep, keep[1:]):
                d = limb.p[b] - limb.p[a]
                for i in range(a + 1, b):
                    t = clamp((limb.p[i] - limb.p[a]) @ d / max(1e-9, float(d @ d)))
                    off = norm(limb.p[i] - limb.p[a] - t * d) + .5 * abs(limb.r[i] - limb.r[a] - t * (limb.r[b] - limb.r[a]))
                    far.append((off, i))
            if not far or max(far)[0] < self.LOOSE:
                break
            keep = sorted(keep + [max(far)[1]])
        return [limb.p[i] for i in keep], [limb.r[i] for i in keep]

    def cuts(self, line, i, r):
        """마디 i와 i+1 사이를 나눌 수. 어느 한쪽 마디가 많이 꺾였으면 늘린다. line은 앞뒤로 한 점씩 더 있는 마디들이다."""
        if self.lod > 1 or r < (.022, .045)[self.lod]:
            return 1
        ways = [line[k + 1] - line[k] for k in (i, i + 1, i + 2)]
        bend = min([float(unit(a) @ unit(b)) for a, b in zip(ways, ways[1:]) if norm(a) > 1e-9 and norm(b) > 1e-9] or [1.])
        return 1 + (bend < (.74, .64)[self.lod]) + (bend < (.64, .5)[self.lod])

    def trace(self, limb):
        """고리마다 (한가운데, 반지름, 밑에서 잰 길이)."""
        if limb.rings is None:
            limb.rings = self.course(limb)
        return limb.rings

    def _frame(self, limb, line):
        """고리마다 (접선, 기준 방향). 이어받은 가지의 첫 고리는 부모의 끝 고리 그대로다."""
        joined = limb.leads and limb.host.style == 'tube'
        after = self.trace(limb.lead)[1][0] if limb.lead and limb.lead.style == 'tube' and self.sway(limb) else line[-1][0]
        c = [line[0][0]] + [x[0] for x in line] + [after]
        normal, out = None, []
        for i in range(len(line)):
            way = unit(c[i + 2] - c[i])
            if joined and not i:
                way, normal = limb.host.tail
            if normal is None:
                normal = self.aim(way)
            normal = unit(normal - (normal @ way) * way)
            out.append((way, normal))
        limb.tail = out[-1]
        return out

    def sway(self, limb):
        """끝 고리를 이어받은 가지 쪽으로 눕히는가."""
        return True

    def _around(self, limb, ring, frame):
        """고리 하나의 점들. 둘레마다 (자리, 겉의 방향, 반지름, 골)."""
        (c, r, at), (way, normal) = ring, frame
        aside, sides, out = self.turn(way, normal), self.sides(limb), []
        for j in range(sides + 1):
            angle = tau * j / sides
            n = normal * cos(angle) + aside * sin(angle)
            wide, face, b = self.skin(limb, angle, n, aside * cos(angle) - normal * sin(angle), limb.start + at, c)
            out.append((c + n * r * wide, face, r, b))
        return out

    def _tube(self, limb):
        sf, sides = limb.mesh, self.sides(limb)
        if limb.leads and limb.host.style == 'tube':
            limb.phase, limb.start = limb.host.phase, limb.host.start + limb.host.rings[-1][2]
        rows, rings = [], self.trace(limb)
        if limb.host and not limb.leads and limb.size >= self.COLLAR[self.lod] and limb.host.style == 'tube':
            rows, rings, frame = self._seat(limb, rings)
        else:
            frame = self._frame(limb, rings)
        for ring, turn in zip(rings, frame):
            rows.append([(q, face, ring[2], r, b) for q, face, r, b in self._around(limb, ring, turn)])
        for i, row in enumerate(rows):
            for j, (q, face, at, r, b) in enumerate(row):
                k = self.dot(limb, sf, q, face, j / sides, limb.start + at, r, b)
                if i and j:
                    sf.quad(k - sides - 2, k - 1, k, k - sides - 1)
        heir = self.sides(limb.next) if limb.next and limb.next.style == 'tube' else 0
        if not limb.root and limb.r[-1] > self.LID[self.lod] and heir < .7 * sides:
            first = len(sf.points) - 1 - sides
            for j in range(1, sides - 1):
                sf.order.extend((first, first + j, first + j + 1))

    def _seat(self, limb, rings):
        """옆 가지의 밑. 둘레의 줄마다 부모의 겉을 뚫고 나오는 데를 찾아, 가지의 겉에서 부모의 겉으로 휘어 드는 치마를 단다.

        치마의 끝은 부모의 겉과 나란히 살에 묻히므로 잘린 모서리가 드러나지 않는다.
        치마의 고리들, 그 위에 이어지는 고리와 그 방향을 돌려준다.
        """
        fine = self.course(limb, fine=True)
        skin = Skin([limb.host] + ([limb.host.next] if limb.host.next and limb.host.next.style == 'tube' else []),
                    limb.p[0], 3.5 * limb.host.r[limb.knot] + 6. * limb.r[0])
        s, r = (np.array([x[k] for x in fine]) for k in (2, 1))
        high = skin.near(np.array([x[0] for x in fine]))[0]
        out = int(np.argmax(high > 1.3 * r)) if (high > 1.3 * r).any() else len(s) - 1
        last = next((i for i, x in enumerate(rings) if x[2] > s[out]), len(rings) - 1)
        frame = self._frame(limb, fine[:out + 1] + rings[last:])
        grid = [self._around(limb, x, f) for x, f in zip(fine[:out + 1], frame)]
        line = np.array([[x[0] for x in row] for row in grid])  # 고리 × 둘레 × 자리
        face = np.array([[x[1] for x in row] for row in grid])
        count = line.shape[1]
        # 둘레의 줄마다 부모의 겉을 지나는 데
        gap = skin.near(line.reshape(-1, 3))[0].reshape(line.shape[:2])
        meet = []
        for j in range(count):
            inside = np.flatnonzero(gap[:, j] < 0.)
            if not len(inside):
                meet.append(float(s[int(gap[:, j].argmin())]))
            elif inside[-1] == out:
                meet.append(float(s[out]))
            else:
                i = int(inside[-1])
                meet.append(float(s[i] + (s[i + 1] - s[i]) * gap[i, j] / (gap[i, j] - gap[i + 1, j])))
        meet = np.array(meet)
        pick = lambda grid, at: np.stack([[np.interp(at[j], s[:out + 1], grid[:, j, a]) for a in range(3)] for j in range(count)])
        thick = np.array([float(np.interp(m, s, r)) for m in meet])
        hit = pick(line, meet)
        over, foot, away = skin.near(hit)
        n = pick(face, meet)
        n /= np.linalg.norm(n, axis=1)[:, None]
        # 가지의 겉이 향한 쪽을 부모의 겉에 눕힌 방향. 치마는 이쪽으로 번진다
        spread = n - (n * away).sum(1)[:, None] * away
        size = np.linalg.norm(spread, axis=1)
        spread /= np.maximum(size, 1e-6)[:, None]
        rising = 1. if limb.p[1] @ skin.axis > limb.p[0] @ skin.axis else -1.
        fall = np.clip(-(spread @ skin.axis) * rising, 0., 1.)  # 가지의 아랫면이면 1
        rise, skirt = self.SKIRT
        up = np.minimum(meet + thick * (rise + .35 * fall), s[out])
        down = thick * (skirt + .55 * fall) * np.clip(size / .35, 0., 1.)
        top, n_top = pick(line, up), pick(face, up)
        n_top /= np.linalg.norm(n_top, axis=1)[:, None]
        _, low, n_low = skin.near(foot + spread * down[:, None])
        mid = .25 * top + .5 * np.where((over > 0.)[:, None], .5 * (hit + foot), foot) + .25 * low
        n_mid = n_top + n_low
        n_mid /= np.linalg.norm(n_mid, axis=1)[:, None]
        host = limb.host.r[limb.knot]
        low = self._sink(skin, low, n_low, .05 * limb.r[0] + .002, .45 * min(limb.r[0], host))
        row = lambda q, n, at, r, b: [(q[j], n[j], float(at[j]), float(r[j]), b[j]) for j in range(count)]
        ribs = [x[3] for x in grid[-1]]
        rows = [row(low, n_low, meet - down, np.full(count, host), [.52] * count)]
        if self.lod == 0:
            rows.append(row(mid, n_mid, meet, .5 * (host + thick), [.5 * (b + .52) for b in ribs]))
        rows.append(row(top, n_top, up, np.array([float(np.interp(x, s, r)) for x in up]), ribs))
        kept = [(x, f) for x, f in zip(rings[last:], frame[out + 1:]) if x[2] > up.max() + .3 * limb.r[0]] or [(rings[-1], frame[-1])]
        return rows, [x for x, _ in kept], [f for _, f in kept]

    @staticmethod
    def _sink(skin, low, normal, depth, most):
        """치마 끝의 점과 그 사이의 모서리를 부모의 살에 묻는다. 오목한 겨드랑이를 건너는 모서리 때문에 지나치게 밀지 않는다."""
        q, sunk = low - normal * depth, np.full(len(low), depth)
        for _ in range(8):
            ends = np.stack([q[:-1] + (q[1:] - q[:-1]) * t for t in (0., .25, .5, .75)], 1)
            gap = skin.near(ends.reshape(-1, 3))[0].reshape(ends.shape[:2]).max(1)
            push = np.where(gap > -.001, gap + .003, 0.)
            move = np.maximum(np.r_[push, push[0]], np.r_[push[-1], push])
            move = np.minimum(move, np.maximum(most - sunk, 0.))
            if move.max() < 1e-4:
                break
            deeper = q - normal * move[:, None]
            fine = skin.near(deeper)[0] < 0.
            q, sunk = np.where(fine[:, None], deeper, q), np.where(fine, sunk + move, most)
        return q

    def _ribbon(self, limb):
        """가늘거나 먼 가지. 마디가 이어진 띠 한두 장이다. 세워 두어 어느 쪽에서 보아도 폭이 남는다."""
        pts, radii = self.path(limb)
        before = self.path(limb.host)[0][-2] if limb.leads else pts[0]
        after = self.path(limb.lead)[0][1] if limb.lead and limb.lead.style else pts[-1]
        line = [before] + list(pts) + [after]
        ways = [unit(line[i + 2] - line[i]) for i in range(len(pts))]
        # 이어받은 띠는 부모의 띠와 같은 면에서 잇는다
        ups, up = [], limb.host.up if limb.leads else None
        for way in ways:
            tall = Y - way[1] * way
            if up is not None and norm(tall) < .25:
                tall = up - (up @ way) * way
            elif up is not None and up @ tall < 0.:
                tall = -tall
            elif norm(tall) < .12:
                tall = X - way[0] * way
            up = unit(tall)
            ups.append(up)
        limb.up = up
        for turn in range(limb.style):
            for i, (p, r, way, up) in enumerate(zip(pts, radii, ways, ups)):
                lean = self.TILT + turn * pi / 2
                flat = np.cross(way, up)
                across = up * cos(lean) + flat * sin(lean)
                bend = float(unit(p - pts[i - 1]) @ way) if i else 1.
                wide = r * self.BROAD * min(1.25, 1. / max(.5, bend))
                for sign in (-1, 1):
                    n = unit(flat + self.ROUND * (sign if cos(lean) > 0. else -sign) * up)
                    k = self.thread(limb, limb.mesh, p + across * sign * wide, n, sign, i, r)
                if i:
                    limb.mesh.quad(k - 3, k - 2, k, k - 1)
