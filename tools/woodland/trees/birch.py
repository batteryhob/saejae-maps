"""물박달나무의 수형 0~2. 물가의 좁은 둔덕에 서는 5~8 m짜리로, 밑동에서 두세 줄기가 갈라진다.

세 거리는 같은 마디와 수관 자리를 쓴다. 난수는 부르는 차례까지 그대로 두어야 같은 나무가 나온다.
"""
from math import cos, pi, sin
from random import Random

import numpy as np

from wood import X, Y, Z, Surface, Wood, key, norm, unit, v

KINDS = ('birch',)
CELL = (0, 629, 624, 1246, 303)  # 활엽수 잎 그림의 칸과 잎자루의 x
SHEET = 1254  # 잎 그림 한 변의 점 수
ROOTS = ((0, 2, 3, 5), (1, 3, 5), (0, 1, 3, 4))  # 수형마다 남길 뿌리. 둘레를 여섯으로 나눈 차례다


def rad(a):
    return v(cos(a), 0., sin(a))


def mix(a, b, t):
    return (1 - t) * a + t * b


class Tree(Wood):
    TUBES = ((.18, (11, 7, 5)), (.08, (9, 6, 4)), (.03, (5, 3, 3)), (0., (3, 3, 3)))  # 이보다 굵으면 거리마다 이만큼 모난 관이다
    BROAD = 1.15
    BOUGH = (.048, .046, .043, .039, .034, .029)  # 옆 가지의 밑 굵기. 위로 갈수록 가늘다

    def __init__(self, kind, form, lod):
        super().__init__(lod)
        self.kind, self.variant = kind, form
        self.leaf = Surface()
        self.grow()
        self.build()

    @property
    def surfaces(self):
        return (('birch_bark', self.wood), ('birch', self.leaf))

    # ---- 줄기 ----

    def spin(self, limb):
        return 0.

    def style(self, limb):
        return 1 if self.lod == 2 and limb.size < .06 else 'tube'

    def sides(self, limb):
        if limb.root:
            return 5 - self.lod
        if limb.leads and not limb.host.host:
            return self.sides(limb.host)  # 밑동을 이어받은 줄기는 밑동의 고리를 그대로 잇는다
        return next(n for least, n in self.TUBES if limb.size > least)[self.lod]

    def sway(self, limb):
        return limb.host is not None  # 밑동의 고리는 땅에 앉은 자리 그대로 둔다

    def aim(self, way):
        return Z if abs(way[2]) < .9 else X

    def turn(self, way, normal):
        return np.cross(way, normal)

    def course(self, limb, fine=False):
        p, r = self.path(limb)
        last = len(p) - 1
        line = ([limb.host.p[-2]] if limb.leads else [p[0]]) + list(p) + [p[-1]]
        way = [unit(line[i + 2] - line[i]) for i in range(last + 1)]
        div = 1
        if self.lod == 0 and last > 1 and limb.size >= .025:
            div = 3 if limb.size > .085 else 2
        rings = []
        for i in range(last):
            d = norm(p[i + 1] - p[i])
            cut = self.cuts(line, i, r[i]) if div == 1 and limb.host else div
            steps = 12 if fine else cut
            for j in range(steps):
                t = j / steps
                a = 1. - t
                at = (p[i] * a + p[i + 1] * t if cut == 1 else
                      a * a * (1 + 2 * t) * p[i] + t * t * (1 + 2 * a) * p[i + 1] + d * a * t * (a * way[i] - t * way[i + 1]))
                rings.append((at, r[i] * a + r[i + 1] * t))
        rings.append((p[-1], r[-1]))
        out, run = [], 0.
        for i, (at, wide) in enumerate(rings):
            run += norm(at - rings[i - 1][0]) if i else 0.
            out.append((at, wide, run))
        return out

    def skin(self, limb, angle, n, lateral, at, centre):
        return 1. + .037 * cos(3 * angle + at * 2), n, 0.

    def dot(self, limb, sf, p, n, u, at, r, b):
        if limb.host is None:
            # 밑동과 뿌리는 마디 사이에서 아랫마디의 굵기를 적는다. 땅을 따라가는 셰이더가 이 값으로 속심을 찾는다
            run = np.cumsum([0.] + [norm(b - a) for a, b in zip(limb.p, limb.p[1:])])
            r = limb.r[min(limb.last, int(np.searchsorted(run, at + 1e-3, 'right')) - 1)]
        g = max(1, min(255, round(1180 * r))) / 255
        return sf.add(p, n, u, at * .66, g, g, g)

    def thread(self, limb, sf, p, n, sign, i, r):
        g = max(1, min(255, round(1180 * r))) / 255
        return sf.add(p, n, .5 + .22 * sign, .28 * i, g, g, g)

    def _tube(self, limb):
        super()._tube(limb)
        if self.lod < 2 or not self.variant or not limb.host:
            return
        # 수형 변형(silhouette.gdshaderinc)은 점만 옮긴다. path()가 편 마디에 가지가 났으면 줄기는 곧게 남고 가지 밑만 휘어 나가므로,
        # 그 높이의 겉에 고리를 더한다. 있던 점은 옮기지 않아 기본형은 그대로다. 수형 0은 줄기를 두고 가지 밑을 옮긴다(_ribbon)
        points, n = limb.mesh.points, self.sides(limb) + 1
        high = [c[1] for c, _, _ in limb.rings]
        for y in sorted({k.p[0][1] for k in limb.kids} - set(high)):
            i = int(np.searchsorted(high, y))
            low, top = (np.array(points[k * n:(k + 1) * n]) for k in (i - 1, i))
            ring = mix(low, top, (y - high[i - 1]) / (high[i] - high[i - 1]))
            ring[:, 3:6] /= np.linalg.norm(ring[:, 3:6], axis=1)[:, None]
            points[i * n:i * n] = map(tuple, ring)
            high.insert(i, y)
            for k in range(len(points) - n + 1, len(points)):
                limb.mesh.quad(k - n - 1, k - 1, k, k - n)

    def _ribbon(self, limb):
        super()._ribbon(limb)
        if self.lod < 2 or self.variant or not limb.host.leads or limb.knot != 4:
            return
        # 수형 0의 이 가지는 leader로 휘면 밑이 곧게 남은 줄기의 겉에서 65 mm까지 나온다. 첫 줄만 반대쪽으로 옮기고 곧게 세워,
        # 세 자세(기본·leader·swept) 모두에서 줄 전체를 줄기 겉보다 9 mm 넘게 속에 둔다. 폭과 둘째 줄부터는 그대로다.
        # 줄기의 마디나 수형 변형을 바꾸면 옮길 거리를 다시 잰다
        foot = limb.p[0] + v(-.067, -.030, -.002)
        for i, sign in enumerate((-1, 1)):
            limb.mesh.points[i] = (*(foot + Y * (sign * limb.r[0] * self.BROAD)), *limb.mesh.points[i][3:])

    # ---- 잎 ----

    def card(self, at, az, pitch, size, tint, roll):
        """잎 그림 한 장. 아래 가운데가 가지에 닿는다."""
        f = self.fleck
        axis = rad(az)
        tip = at + unit(axis + Y * pitch) * size
        width = size * f(.97, 1.22)
        color = [int(x * 250) / 255 for x in (tint, f(.21, .97), f(.06, .98))]
        normal = unit(axis * f(.61, .95) + Y * f(.54, 1.4))
        x0, y0, x1, y1, root = CELL
        axis = unit(tip - at)
        side = unit(np.cross(axis, Z if abs(axis[1]) > .75 else Y))
        across = cos(roll) * side + sin(roll) * np.cross(side, axis)
        front = np.cross(across, axis)
        steps = 2 if self.lod < 1 else 1
        for i in range(steps + 1):
            t = i / steps
            pos = at + (tip - at) * t + front * sin(pi * t) * .088 * size
            for sign, x in ((-1, x0), (1, x1)):
                self.leaf.add(pos + across * width * ((x - root) / (x1 - x0)), unit(normal + across * .13 * sign),
                              x / SHEET, (y1 + (y0 - y1) * t) / SHEET, *color)
            k = len(self.leaf.points)
            if i:
                self.leaf.quad(k - 4, k - 2, k - 1, k - 3)

    def spray(self, pos, az, scale, rise):
        """잔가지와 잎 한 다발. 중경과 원경은 가지 없이 잎만 줄여 단다."""
        f = self.fleck
        self.load[key(pos)] = .012
        if self.lod == 2:
            for j in (-1, 1):
                self.card(pos - .25 * rad(az), az + j * .58, rise + .02, 1.50 * scale, .65, j * 1.14)
            return
        if self.lod == 1:
            for j in range(6):
                self.card(pos, az + (j - 2.5) * .57, rise + f(-.68, .64), 1.01 * scale, f(.3, .96), f(-1.28, 1.28))
            return
        for j in range(4):
            a = az + (j - 1.5) * .85 + f(-.24, .24)
            arm = unit(rad(a) + Y * (rise + f(-.6, .6))) * f(.42, .82) * scale
            line = [pos + arm * t + Y * (.115 * scale * sin(pi * t)) for t in (0., .22, .47, .74, 1.)]
            self.sprig(line, [.012, .0095, .007, .0045, .002])
            for k, origin in enumerate(line[1:]):
                swing = -1 if (k + j) % 2 == 0 else 1
                b = a + f(.65, 1.28) * swing
                pitch = rise + f(-.40, .41)
                spur = origin + unit(rad(b) + Y * pitch) * .186 * scale
                self.sprig([origin, spur], [.0046, .001])
                for off in (-.6, .6):
                    self.card(spur, b + off, pitch + f(-.38, .36), f(.36, .60) * scale, .32 + .18 * k, swing * off + .38)
            self.card(line[-1], a, f(-.37, .7), .55 * scale, .93, f(-1.25, 1.25))

    # ---- 뼈대 ----

    def grow(self):
        form, lod = self.variant, self.lod
        high, lean, low = ((5.10, 1.08, .56), (6.66, .72, 1.70), (7.52, 1.45, .31))[form]  # 키, 옆으로 기운 폭, 갈라지는 높이
        rand = Random((1437, 2126, 8831)[form]).uniform
        self.fleck = Random((8599, 4100, 6367)[form]).uniform
        phi = rand(-.38, .38)
        side = rad(phi + pi / 2)
        fork = Y * low + rad(phi) * .10
        self.branch([Y * -.28, Y * .03, fork * .57, fork], [.32, .277, .222, .207])
        if lod < 2:  # 원경의 뿌리는 far_roots.gd가 옮긴다
            for i in ROOTS[form]:
                axis = rad(i * 1.047 + .12)
                self.branch([fork * .34 + axis * .072, Y * .059 + axis * .28, Y * -.025 + axis * .49, Y * -.13 + axis * .76],
                            [.117, .089, .056, .005], root=True)
        for j in range((2, 2, 3)[form]):
            a = phi + (0., 3.24, 1.62)[j] + rand(-.12, .12)
            u = rad(a)
            end = u * (lean * (.70, 1.12, 1.02)[j]) + Y * (high - (.0, .73, 1.18)[j])
            points = [fork]
            for i in range(1, 8):
                t = i / 7.
                points.append(mix(fork, end, t) + sin(t * pi) * (u * .119 + side * (.141 * cos(6 * t) + rand(-.051, .051))))
            self.branch(points, [(.154, .124, .092)[j] * (1. - (i / 7.) ** 1.45 * .877) for i in range(8)])
            for k in range(2, 8):
                b = a + (.42, -.96, 1.38, -1.47, .05, .79)[k - 2] + rand(-.26, .26)
                rise = rand(.35, .68)
                length = (1.03 + .23 * form) * rand(.84, 1.16) * (1. - .092 * (k - 2))
                base, way, flank = points[k], rad(b), rad(b + pi / 2)
                bough = [base, base + way * (length * .42) + Y * .17 + flank * .13,
                         base + way * (length * .70) + Y * (rise * .51) + flank * .08, base + way * length + Y * rise]
                scale = rand(.84, 1.05) * (.97 + form * .046)
                if lod == 2 and k % 2 == 1 and k != 7:
                    continue
                self.branch(bough, [self.BOUGH[k - 2] * q for q in (1., .73, .48, .19)])
                for h in range((2, 1, 0)[lod]):
                    spur = bough[1 + h]
                    az = b + (-1 if h == 0 else 1) * 1.12
                    tip = spur + rad(az) * .42 + Y * (.39 - h * .16)
                    self.branch([spur, mix(spur, tip, .54) + Y * .047, tip], [.022, .013, .003])
                    self.clump(self.spray, tip, az, scale * .77, rise - .35)
                self.clump(self.spray, bough[-1], b, scale, rise - .19)
            self.clump(self.spray, points[-1], a, .94, .88)
