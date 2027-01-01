"""적송과 활엽수 넷(산벚, 단풍, 참나무, 황엽)의 수형 0~2.

적송의 줄기와 큰 가지는 손으로 정한 마디를 따르고, 활엽수는 수형마다 정한 줄기에 가지의 높이·방향·길이를 적었다.
세 거리는 같은 마디와 수관 자리를 쓴다. 난수는 부르는 차례까지 그대로 두어야 같은 나무가 나온다.
"""
from math import atan2, cos, pi, sin, tau
from random import Random

import numpy as np

from wood import X, Y, Z, Surface, Wood, key, norm, unit, v

KINDS = ('pine', 'maple', 'cherry', 'oak', 'gold')
ATLAS = {'pine': (0, 0, 629, 600, 303), 'cherry': (638, 0, 1253, 598, 935), 'maple': (0, 610, 630, 1253, 312),
         'gold': (627, 628, 1253, 1244, 939), 'oak': (0, 629, 624, 1246, 303)}  # 잎 그림의 칸과 잎자루의 x
SHEET = 1254.  # 잎 그림 한 변의 점 수
TINT = {'pine': .79, 'maple': .55, 'cherry': .365, 'gold': .44, 'oak': .26}  # 수피 셰이더가 수종을 읽는 R
KNEE = .29  # 근경 잔가지의 마디가 옆으로 나가는 한계. 그 가지의 길이에 견준다

# 활엽수의 줄기. 높이를 열둘로 나눈 마디마다 (x, z)
SHAFTS = {
    'cherry': [
        ((.0, .04), (.08, -.09), (.31, -.03), (.4, -.01), (.69, -.02), (.84, .24), (1.07, .41), (.83, .58), (.73, .65), (.67, .89), (.5, 1.06), (.19, 1.31)),
        ((-.07, .03), (-.22, .06), (-.41, .03), (-.51, -.08), (-.65, -.13), (-.49, -.1), (-.28, -.04), (.04, .04), (.13, .21), (.39, .17), (.63, .08), (.81, -.13)),
        ((.1, -.04), (.23, -.04), (.45, -.11), (.63, -.29), (.77, -.37), (.98, -.53), (1.13, -.49), (1.5, -.35), (1.6, -.19), (1.56, .16), (1.33, .48), (1.22, .77))],
    'oak': [
        ((.09, .07), (.32, .08), (.57, .13), (.67, .2), (.56, .31), (.26, .41), (.07, .49), (-.21, .61), (-.43, .93), (-.55, 1.07), (-.74, 1.15), (-.98, 1.19)),
        ((.07, .06), (.13, .14), (.21, .16), (.38, .07), (.54, .18), (.4, .14), (.29, .13), (.36, .03), (.51, -.11), (.43, -.26), (.27, -.32), (.03, -.43)),
        ((-.09, .06), (-.16, .16), (-.4, .29), (-.41, .24), (-.7, .15), (-.78, .3), (-.67, .24), (-.61, .2), (-.45, -.04), (-.39, -.08), (-.54, -.17), (-.86, -.26))],
    'maple': [
        ((.04, .05), (.26, .13), (.46, .19), (.42, .2), (.29, .17), (.03, .04), (-.31, -.07), (-.45, -.09), (-.34, .03), (-.09, .13), (.12, .07), (.2, -.07)),
        ((-.14, .03), (-.34, .12), (-.54, .29), (-.89, .48), (-1., .51), (-1.14, .42), (-1.08, .36), (-.76, .32), (-.69, .37), (-.52, .6), (-.64, .82), (-1.02, 1.1)),
        ((-.03, -.08), (-.19, -.12), (-.16, -.08), (.05, -.13), (.41, -.09), (.75, .0), (.86, -.16), (1.04, -.2), (1.39, -.14), (1.51, .09), (1.49, .16), (1.46, .36))],
    'gold': [
        ((.09, .01), (.17, .04), (.27, -.13), (.28, -.19), (.44, -.27), (.67, -.29), (.8, -.4), (.77, -.44), (.79, -.37), (.65, -.29), (.51, -.25), (.48, -.11)),
        ((-.1, .01), (-.16, .03), (-.13, .16), (-.07, .21), (-.14, .27), (-.39, .21), (-.55, .18), (-.64, .32), (-.79, .44), (-1.07, .5), (-1.13, .33), (-1.39, .12)),
        ((.04, .02), (.07, .17), (.24, .25), (.48, .25), (.63, .26), (.82, .09), (.86, -.12), (.72, -.34), (.57, -.42), (.28, -.34), (.08, -.24), (-.11, -.19))]}
HEIGHT = {'cherry': (6.12, 6.37, 5.72), 'oak': (6.13, 7.15, 6.74), 'maple': (5.87, 5.62, 5.86), 'gold': (7.48, 6.38, 6.56)}
# 수형마다 남길 뿌리. 둘레에 일곱을 적고 여기 든 차례의 것만 그린다. K·L의 불탄 나무(burn.gd)는 근경 줄기의 점을 셋마다 하나씩 읽으므로,
# 거기 서는 pine·oak·maple은 뺀 뿌리의 근경 점이 3의 배수여야 탄 면의 방향이 그대로다
ROOTS = {'pine': ((2, 4, 6), (0, 1, 3, 5), (1, 3, 5, 6)), 'cherry': ((1, 2, 4, 6), (0, 2, 4), (1, 3, 4, 6)),
         'oak': ((0, 2, 3, 5), (1, 2, 4, 5, 6), (0, 1, 3, 5)), 'maple': ((2, 4, 6), (1, 2, 4, 5, 6), (1, 3, 4, 6)),
         'gold': ((0, 1, 3, 5), (0, 2, 4), (0, 2, 4, 5))}
GIRTH = {'cherry': .26, 'oak': .323, 'maple': .245, 'gold': .249}
STRETCH = {'cherry': (1.02, .93, 1.11), 'oak': (1.08, .9, .98), 'maple': (1., 1.02, .91), 'gold': (.83, 1.2, 1.02)}
# 큰 가지마다 (난 마디, 방향, 길이, 끝의 높이). 기운 정도를 달리해 아래 갈래 사이로 빛이 든다
BOUGHS = {
    'maple': ((4, .18, 2.89, 2.71), (5, 3.22, 3.26, 3.21), (7, 4.88, 2.42, 3.47), (8, 1.76, 2.31, 4.35),
              (9, .39, 2.84, 4.34), (10, 2.89, 2.01, 5.15), (11, 4.49, 1.66, 5.43)),
    'gold': ((4, .16, 2.1, 3.37), (5, 2.68, 2.11, 3.81), (6, 4.42, 1.94, 4.16),
             (7, 1.43, 1.76, 4.85), (9, 3.09, 1.62, 5.14), (10, .17, 1.41, 5.43), (11, 4.59, 1.32, 6.08)),
    'cherry': ((4, 3.53, 3.19, 3.37), (5, .21, 2.71, 3.18), (6, 1.82, 2.86, 3.89),
               (7, 5.42, 2.41, 4.15), (8, 3.03, 2.52, 4.54), (9, .61, 2.22, 5.16), (10, 4.64, 1.87, 5.51)),
    'oak': ((4, .29, 2.94, 3.27), (5, 3.05, 2.79, 3.87), (6, 1.7, 2.43, 4.29),
            (7, 5.05, 2.93, 4.45), (8, .51, 2.31, 4.83), (10, 3.03, 1.94, 5.63), (11, 5.89, 1.74, 5.79))}


def rad(a):
    return X * cos(a) + Z * sin(a)


def arc(t):
    return sin(pi * t)


def cubic(a, b, da, db, t):
    d = np.linalg.norm(a - b)
    return (a * (1. - t) ** 2 * (1. + 2. * t) + b * t * t * (3. - 2. * t)
            + d * (1. - t) * t * (da * (1. - t) - db * t))


class Tree(Wood):
    TUBES = ((.225, (13, 7, 5)), (.09, (8, 5, 4)), (.035, (6, 4, 3)), (0., (3, 3, 3)))  # 이보다 굵으면 거리마다 이만큼 모난 관이다
    THIN = (.0115, .057, .105)  # 거리마다 이보다 가늘면 띠로 그린다
    BROAD = 1.17

    def __init__(self, kind, form, lod):
        super().__init__(lod)
        self.kind, self.variant = kind, form
        self.seed = 1007 * (KINDS.index(kind) + 1) + form * 1319 + 9329
        self.leaf = Surface()
        self.crowns = []
        self.arb = Random(self.seed + 11911)
        self.grain = Random(self.seed + 54321)
        (self.pine if kind == 'pine' else self.broad)()
        for i, crown in enumerate(self.crowns):
            (self.needles if kind == 'pine' else self.sprays)(*crown, Random(self.seed + i * 3467 + 73103))
        self.build()

    @property
    def surfaces(self):
        return (('bark', self.wood), (self.kind, self.leaf))

    # ---- 줄기 ----

    def spin(self, limb):
        """골의 위상. 관으로 그리는 가지마다 난수를 하나씩 쓴다."""
        return self.grain.random() * tau if limb.size >= self.THIN[self.lod] or limb.root else 0.

    def style(self, limb):
        if limb.root or limb.size >= self.THIN[self.lod]:
            return 'tube'
        return 1 if limb.size < (.025, .025, .10)[self.lod] else 2

    def sides(self, limb):
        if limb.root:
            return (6, 3, 3)[self.lod]
        return next(n for least, n in self.TUBES if limb.size > least)[self.lod]

    def aim(self, way):
        return X if abs(way[0]) < .85 else Z

    def turn(self, way, normal):
        return np.cross(way, normal)

    def course(self, limb, fine=False):
        pts, radii = self.path(limb)
        start, last = limb.size, len(pts) - 1
        line = ([limb.host.p[-2]] if limb.leads else [pts[0]]) + list(pts) + ([limb.lead.p[1]] if limb.lead else [pts[-1]])
        ways = [unit(line[i + 2] - line[i]) for i in range(last + 1)]
        rings, run = [], 0.
        for i in range(last):
            p, q = pts[i], pts[i + 1]
            dist = norm(q - p)
            div = 1
            if self.lod == 0 and start > .06:
                div = min(5, max(2, int(dist / .18) + 1)) if start > .08 else 2
            elif self.lod == 1 and start > .21 and dist > .61:
                div = 2
            elif not limb.root:
                div = self.cuts(line, i, radii[i])
            steps = 12 if fine else div
            for j in range(steps):
                u = j / steps
                at = p + (q - p) * u if div == 1 else cubic(p, q, ways[i], ways[i + 1], u)
                # 마디 사이가 살짝 조인다
                wide = (radii[i] * (1. - u) + radii[i + 1] * u) * (1. - (.05 if start > .045 else .02) * arc(u))
                rings.append((at, wide, run + dist * u))
            run += dist
        rings.append((pts[-1], radii[-1], run))
        return rings

    def skin(self, limb, angle, n, lateral, at, centre):
        ribs = .057 * sin(angle * 3 + limb.phase + at * .87) + .04 * sin(angle * 5. + at * 2.7 + limb.phase * .6)
        return 1. + ribs * (1.12 if centre[1] < .55 else 1.), n, .52 + ribs * 2.3

    def dot(self, limb, sf, p, n, u, at, r, b):
        return sf.add(p, n, u, at * .66, TINT[self.kind], r * 3.3, b)

    def thread(self, limb, sf, p, n, sign, i, r):
        return sf.add(p, n, .5 + .22 * sign, .28 * i, TINT[self.kind], r * 3.3, .52)

    def roots(self, foot, r):
        if self.lod == 2:
            return  # far_roots.gd가 중경의 뿌리를 옮긴다
        rand = Random(self.seed + 55).uniform
        for i in range(7):
            a = i * tau / 7 + rand(-.14, .14)
            width = r * rand(.26, .41)
            span = r * rand(2.4, 3.8)
            start = foot * .48 + Y * .24
            self.branch([start + .25 * r * rad(a), rad(a + .1) * r * .9 + Y * .16 + foot * .29,
                         rad(a - .15) * span * .60 + Y * .037, rad(a + .09) * span * .87 - Y * .075,
                         rad(a + .17) * span - Y * .25],
                        [width * 1.4, width, width * .6, width * .29, .005], root=True)
            if i not in ROOTS[self.kind][self.variant]:
                self.limbs.pop()  # 적기만 하고 그리지 않는다. 쓰는 난수가 그대로라 남은 뿌리와 가지가 바뀌지 않는다

    def stob(self, root, az, size):
        """마른 삭정이. 자리마다 굽은 정도와 곁눈의 쪽이 다르다."""
        if self.lod:
            return
        rand = Random(round(1e3 * (root[0] * 7.1 + root[1] * 3.7 + root[2] * 5.3 + az))).uniform
        u = rad(az)
        side = rad(az + pi / 2) * (1 if rand(-1., 1.) > 0. else -1)
        lift, sway = rand(.16, .40), rand(-.06, .12)
        joints = [root, root + size * (u * .48 + Y * .09), root + size * (u * .78 + side * sway + Y * (.10 + .42 * lift)),
                  root + size * (u * rand(.94, 1.10) + side * 1.3 * sway + Y * (.13 + lift))]
        self.branch(joints, [.039 * size, .029 * size, .017 * size, .002])
        fork = joints[1 if rand(-1., 1.) > 0. else 2]
        reach = size * rand(.20, .34)
        self.branch([fork, fork + reach * (u * .52 - side * .40 + Y * .10), fork + reach * (u * .94 - side * .62 + Y * .34)],
                    [.015 * size, .009 * size, .002])

    def arm(self, anchor, taper, az, pitch, reach, turn=0., sag=0., n=4):
        rand = self.arb.uniform
        points = [anchor]
        phi = rand(1.42, 2.38)
        side = rad(az + pi * .5)
        for i in range(1, n + 1):
            t = i / n
            p = anchor + rad(az + turn * t) * reach * t
            p += Y * (t * pitch + arc(t) * sag + .049 * sin(t * pi * phi))
            if i < n:
                p += side * rand(-.064, .083) + Y * rand(-.042, .042)
            points.append(p)
        return self.branch(points, [taper * ((1. - i / n) ** .74 * .81 + .19) for i in range(n + 1)])

    def form(self, anchor, width, *controls):
        return self.branch([anchor] + [v(*c[:3]) for c in controls], [width] + [float(c[3]) for c in controls])

    def crown(self, foot, scale, az, tilt=0., light=.5):
        self.load[key(foot)] = .015 if self.kind == 'pine' else .013
        self.crowns.append((foot, scale, az, tilt, light))

    # ---- 잎 ----

    def card(self, base, end, width, roll, normal, tone, index, bow=.0, backward=False):
        """잎 그림 한 장. 아래 가운데가 가지에 닿는다. B는 잎자루에서 잰 몫이라 바람에 밑이 떨어지지 않는다."""
        x0, y0, x1, y1, root = ATLAS[self.kind]
        axis = unit(end - base)
        side = unit(np.cross(axis, Y if abs(axis[1]) < .95 else Z))
        front = np.cross(side, axis)
        across = side * cos(roll) + front * sin(roll)
        front = np.cross(across, axis)
        sf = self.leaf
        for t in ((0, .52, 1) if abs(bow) > .001 else (0, 1)):
            centre = base + (end - base) * t + front * arc(t) * bow
            for x in (x0, x1):
                s = (x - root) / (x1 - x0) * (-1 if backward else 1)
                n = unit(normal + across * .42 * s + axis * .22 * t)
                sf.add(centre + across * s * width, n, x / SHEET, (y1 + (y0 - y1) * t) / SHEET, tone + .17 * t, index, t)
            k = len(sf.points)
            if t:
                sf.quad(k - 4, k - 2, k - 1, k - 3)

    def needle(self, base, ray, side, width, tone, index, n):
        """솔잎 그림 앞에 서는 바늘 하나. UV에 바늘 밑에서 벗어난 만큼을 적어 눈이 쌓이면 밑으로 줄어든다."""
        sf = self.leaf
        mid = base + ray * .44 + side * .52 * width
        i = len(sf.points)
        for point, light in ((base, tone - .15), (mid + side * width, tone), (base + ray, tone + .16), (mid - side * width, tone + .07)):
            dx, dy, dz = point - base
            sf.add(point, n, .113 + .062 * dx, .125 + .062 * dz, light, index, dy * 2.48, .30)
        sf.quad(i, i + 1, i + 2, i + 3)

    def pad(self, point, az, size, tone, index, bias):
        """바늘 한 무더기를 받치는 낮은 쐐기. 여덟 모가 저마다 달라 눈이 얹히면 끊긴 턱으로 보인다."""
        sf = self.leaf
        d, side, uv = rad(az), rad(az + pi * .5), (.113, .125)
        top = len(sf.points)
        rise = .254 + bias + .047 * sin(az * 3.1)
        ring = ((-.025, -.59, .004), (.419, -.271, -.042), (.547, -.086, -.072), (.395, .116, -.11),
                (.397, .477, -.126), (-.077, .493, -.143), (-.349, .093, -.055), (-.30, -.254, .008))
        sf.add(point + size * (d * .086 + Y * (rise + .16)), unit(Y + .18 * d), *uv, tone + .17, index, .43, .15)
        for x, z, y in ring:
            edge = d * x + side * z
            sf.add(point + size * (edge * .546 + d * .06 + Y * (rise + .082 + y * .53)), unit(Y + edge * .49), *uv, tone + .144, index, .34, .15)
            sf.add(point + size * (edge + Y * (rise + y)), unit(Y * .347 + edge), *uv, tone - .047, index, .31, .109)
        tip = len(sf.points)
        sf.add(point - Y * size * .03, unit(Y + d * .75), *uv, tone - .28, index, 0., .062)
        for col in range(len(ring)):
            a, b = top + col * 2 + 1, top + (col + 1) % len(ring) * 2 + 1
            sf.order.extend((top, a, b))
            sf.quad(a, a + 1, b + 1, b)
            sf.order.extend((tip, b + 1, a + 1))

    def bloom(self, base, normal, spin, size, tone, index):
        """벚꽃 한 송이. 끝이 갈라진 꽃잎 다섯이 위로 오므라져 아래 가지에서 올려다보아도 꽃으로 보인다."""
        sf, uv = self.leaf, (.698, .139)
        side = unit(np.cross(normal, Y if abs(normal[1]) < .957 else X))
        up = np.cross(side, normal)
        hub = len(sf.points)
        sf.add(base, normal, *uv, tone - .43, index, 0., .39)
        for t in range(5):
            phi = spin + tau * t / 5.
            for j, (offset, radius) in enumerate(((-.613, .29), (-.356, .912), (-.142, 1.), (.0, .854), (.216, .987), (.364, .902))):
                angle = phi + offset
                ray = cos(angle) * side + sin(angle) * up
                radius *= 1. + .096 * cos(phi + .827)
                sf.add(base + size * radius * (ray + normal * (.124 + .087 * cos(angle * 2.))), unit(normal - .32 * ray),
                       *uv, tone + .098 + .05 * cos(phi), index, .49 * radius, .39)
                sf.order.extend((hub, hub + 1 + t * 6 + j, hub + 1 + (t * 6 + j + 1) % 30))

    def palm(self, base, ray, side, size, tone, index, n):
        """단풍잎 한 장. 아홉 갈래와 좁은 골이 앞에 선 층의 윤곽을 깬다."""
        sf, uv = self.leaf, (.16, .762)
        axis = unit(ray)
        k = len(sf.points)
        sf.add(base, n, *uv, tone - .21, index, 0., .36)
        for j in range(19):
            u = (j - 9) / 9
            a = u * 2.29
            scale = .33 if j in (0, 18) else (1. - .39 * abs(u)) * (1. if j % 2 else .429)
            sf.add(base + size * scale * (axis * cos(a) + side * sin(a) - n * abs(u) * .19), unit(n + side * .74 * u),
                   *uv, tone + .1 * sin(a), index, .28 * scale, .36)
            if j:
                sf.order.extend((k, k + j, k + j + 1))

    def needles(self, p, s, a, tilt, tone, rand):
        """적송의 잎 한 다발. 근경과 중경은 같은 축 다섯을 쓰고 원경은 세 장으로 줄인다."""
        f = rand.uniform
        shade = f(.03, .97)
        if self.lod == 2:
            for i in range(3):
                u = rad(a + (i - 1.0) * 2.09)
                self.card(p, p + s * (u * 1.16 + Y * (.52 + tilt + (i % 2) * .16)), s * 1.78, .8 if i % 2 else -.6, unit(Y + u * .69),
                          tone + f(-.19, .07), shade)
            return
        axes = []
        for j in range(5):
            az = a + tau * j / 5 + f(-.25, .25)
            arch = f(-.1, .13)
            extent = f(.49, .81)
            tip = p + s * (rad(az) * extent + Y * (tilt + .18 + arch))
            base = p + s * (rad(az + f(-.32, .32)) * extent * .53 + Y * (tilt * .6 + .09 + arch))
            axes.append((base, tip, az, arch))
        for base, tip, az, arch in axes:
            u = rad(az)
            if self.lod == 1:
                self.branch([p, base], [.02, .009])
                for i in range(3):
                    aim = rad(az + (i - 1) * .84)
                    self.card(base, tip + s * (aim * .64 + Y * (.46 + .17 * (i == 1))), s * .98, (-.69, .06, .64)[i], unit(Y + aim * .73),
                              tone + f(-.18, .06), shade)
                continue
            self.branch([p, base, tip], [.018 * s, .010 * s, .004])
            for k in range(3):
                delta = (k - 1) * .99 + f(-.22, .23)
                anchor = base if k == 0 else tip
                point = anchor + s * (rad(az + delta) * f(.12, .23) + Y * f(.068, .183))
                self.branch([anchor, point], [.009, .003])
                for t in range(3):
                    angle = az + delta + (t - 1) * .79 + f(-.48, .48)
                    pitch = (.51, 1.04, .21)[t] + f(-.18, .18)
                    aim = rad(angle)
                    dist = s * f(.36, .58)
                    self.card(point, point + dist * (aim * cos(pitch) + Y * sin(pitch)), dist * f(1.17, 1.46), (-.74, .06, .69)[t] + f(-.41, .4),
                              unit(Y * .84 + aim * .67 + u * .49), tone + .077 * t + .27 * arch + f(-.23, -.03), shade, backward=t == 2)
                if k == 1:
                    self.pad(point, az + delta, s * .91, tone, shade, .35 * arch)
                    # 바늘은 고르게 두르지 않고 한쪽으로 모은다
                    phase = az + delta + f(-.36, .27)
                    pole, sweep = rad(phase), rad(phase + pi * .5)
                    for n in range(8):
                        d = (n - 3.5) * .216 + f(-.09, .09)
                        ray = s * f(.286, .479) * (pole * (.869 + abs(d) * .248) + Y * (.72 - .331 * abs(d)) + sweep * d)
                        cross = unit(sweep + pole * f(-.36, .36))
                        self.needle(point + pole * s * f(.068, .086) + sweep * d * s * .184 + Y * s * .155, ray, cross, s * f(.023, .045),
                                    tone + f(-.02, .37), shade, unit(Y + pole * .66 + sweep * d))

    def sprays(self, p, s, a, tilt, tone, rand):
        """활엽수의 잎 한 다발. 겹친 잔가지 다섯이 바깥으로 벌어진다."""
        f = rand.uniform
        hue = f(.08, .98)
        bud = Random(87 + int(hue * 1e7)).uniform
        maple, cherry = self.kind == 'maple', self.kind == 'cherry'
        if self.lod == 2:
            for i in range(2):
                u = rad(a + (i - .5) * 2.08)
                aim = unit(u + Y * (tilt + .42 + f(-.33, .24)))
                self.card(p, p + aim * s * 1.3, 2.02 * s, (1.27, -.8)[i], unit(u * .7 + Y), tone + f(-.12, .0), hue)
            return
        shoots = []
        for j in range(5):
            az = a + (j - 2.) * .94 + f(-.28, .19)
            slope = tilt + (f(-.69, .28) if maple else f(-.38, .67))
            u = rad(az)
            direction = unit(u + Y * slope)
            extent = f(.40, .74) * s
            bow = rad(az + 1.57) * f(-.13, .14) + Y * (.129 if maple else .035)
            if self.lod == 0:
                # 짧은 잔가지가 예순 도 넘게 꺾이지 않게 한다. 중경의 잔가지는 이 마디에서 끝나 꺾일 데가 없다.
                # 거기서도 마디를 당기면 마디에 달린 잎 그림이 돌아가 모서리가 처지고, 비탈에 선 나무의 잎이 땅에 닿는다
                aside = bow - direction * float(bow @ direction)
                bow -= aside * max(0., 1. - KNEE * extent / max(1e-9, norm(aside)))
            shoots.append((az, u, p + direction * extent, p + direction * extent * .51 + bow, slope))
        for j, (az, u, tip, knee, slope) in enumerate(shoots):
            if self.lod == 1:
                self.branch([p, knee], [.019, .008])
                for k in range(2):
                    aim = rad(az + .72 * k)
                    self.card(knee if k else p, tip + s * (aim * .62 + Y * (tilt * .23 + .48 - .68 * k)), s * 1.07,
                              f(.3, 1.41) if k else f(-1.48, -.52), unit(Y + aim * .63), tone + .13 * slope + f(-.26, .08), hue)
                continue
            self.branch([p, knee, tip], [.019, .013, .004])
            for k in range(2):
                anchor = knee if k == 0 else tip
                angle = az + (.93 if k == 0 else -.72) + f(-.31, .31)
                point = anchor + s * (rad(angle) * f(.095, .21) + Y * f(-.15, .17))
                self.branch([anchor, point], [.007, .002])
                for i in range(3):
                    phi = angle + (i - 1) * 1.19 + f(-.58, .51)
                    pitch = slope * .32 + f(-.647, .617) + (.133 if cherry else -.04)
                    extent = s * f(.55, .743)
                    self.card(point, point + extent * unit(rad(phi) + Y * pitch), extent * f(1.04, 1.41), f(-.36, .39) + (i - 1) * .99,
                              unit(Y * .85 + rad(phi) * .72 + u * .46), tone + .16 * slope + f(-.23, .10), hue,
                              bow=.064 * extent if k == 0 else 0., backward=i == 1)
                if cherry and k == 1 and j == 2:
                    # 바깥 잔가지 끝에는 꽃 두 송이를 단다. 나머지 수관은 잎 그림이 맡는다
                    way = unit(u + Y * bud(-.46, .32))
                    knot = point + way * s * .36
                    side = rad(az + pi * .5)
                    self.branch([point, knot], [.005, .002])
                    for turn in (-1, 1):
                        end = knot + s * (way * bud(.19, .30) + side * .111 * turn + Y * .055 * turn)
                        self.branch([knot, end], [.003, .001])
                        n = unit(way + side * turn * .271 + Y * bud(-.51, .22))
                        self.bloom(end, n, bud(0., 2.), .081 * bud(.78, 1.22) * (.35 + .8 * s), tone + .11, hue)
                if maple and k == 1 and j % 2 == 1:
                    for i in range(2):
                        theta = angle - .63 + i * 1.26
                        aim, side = rad(theta), rad(theta + pi * .5)
                        pitch = f(-1.37, .11)
                        way, n = unit(aim + Y * pitch), unit(Y - pitch * aim)
                        width = f(.107, .173) * (.35 + .70 * s)
                        t = f(-1.15, 1.15)
                        end = point + way * s * (.42 + .136 * i)
                        self.branch([point, end], [.004, .0015])
                        self.palm(end, way, side * cos(t) + n * sin(t), width, tone + f(.01, .38), hue, n * cos(t) - side * sin(t))

    # ---- 뼈대 ----

    def pine(self):
        """적송. 이어진 굵은 가지의 흐름이 먼저 읽히고, 어두운 솔잎 날개는 바깥 셋째 몫에 모인다."""
        if self.variant == 0:
            # 드러누운 외줄기. 아래 가지가 처졌다가 들린다
            t = self.form(v(.02, -.27, .05), .47,
                          (-.05, .11, .08, .391), (-.17, .54, .07, .337), (-.31, 1.12, -.02, .315),
                          (-.27, 1.55, -.11, .292), (-.10, 1.92, -.17, .281), (.36, 2.49, -.18, .27),
                          (.51, 2.94, -.09, .254), (.52, 3.55, .02, .22), (.64, 3.94, .08, .205),
                          (1.14, 4.46, .21, .17), (1.58, 4.75, .41, .154), (1.82, 5.08, .54, .139),
                          (1.77, 5.52, .47, .12), (1.93, 6.03, .22, .102), (2.18, 6.39, .08, .097),
                          (2.31, 6.88, -.02, .073), (2.68, 7.19, -.12, .061), (2.93, 7.29, -.16, .045),
                          (3.15, 7.51, -.14, .026))
            r = self.form(t[8], .147, (.99, 3.62, .02, .127), (1.57, 3.59, -.02, .112),
                          (1.96, 3.38, -.13, .098), (2.42, 3.22, -.19, .084), (2.85, 3.22, -.35, .067),
                          (3.21, 3.36, -.52, .053), (3.68, 3.39, -.66, .038), (3.98, 3.65, -.79, .018))
            l = self.form(t[6], .182, (.28, 3.08, .04, .16), (-.05, 3.49, .18, .148),
                          (-.58, 3.74, .19, .124), (-1.06, 4.14, .22, .119), (-1.28, 4.47, .31, .102),
                          (-1.36, 5.06, .34, .087), (-1.66, 5.48, .57, .062), (-1.68, 5.85, .78, .045),
                          (-1.95, 6.21, .84, .026))
            ll = self.form(l[4], .092, (-1.62, 4.21, .05, .077), (-2.01, 4.29, -.14, .066),
                           (-2.32, 4.27, -.23, .054), (-2.71, 4.50, -.37, .047), (-3.17, 4.71, -.39, .033), (-3.35, 4.97, -.43, .018))
            k = self.form(t[14], .09, (1.52, 6.31, .09, .08), (1.25, 6.56, -.1, .063),
                          (.97, 6.65, -.42, .056), (.44, 6.67, -.62, .04), (.09, 6.96, -.73, .021))
            ends = ((t, 1.05, .3), (l, 1.06, -.12), (r, 1.16, -.05), (ll, .93, -.21), (k, 1.18, .04))
            # 난 마디, 방향, 길이, 오름, 수관의 크기, 끝에서 도는 각, 처짐
            shoots = ((l[5], 4.40, 1.81, .68, .89, -.27, -.21), (l[5], 1.61, 1.97, .41, 1.01, .26, -.32),
                      (l[7], 5.14, 1.25, .78, .81, .12, -.24), (ll[3], 2.42, 1.25, .28, .84, .08, -.13),
                      (r[5], 1.20, 1.17, .31, .79, .19, -.15), (r[3], 4.58, 1.47, .59, .91, .39, -.27),
                      (t[10], 1.62, 2.38, .35, .98, .12, -.17), (t[10], 1.19, 1.82, .94, .87, -.04, -.23),
                      (t[11], 4.58, 2.78, .74, 1.07, -.24, -.29), (t[12], 4.92, 1.98, .70, .89, .26, -.33),
                      (t[12], .21, 2.08, .44, 1.07, .20, -.26), (t[13], -.28, 1.49, .54, .98, .21, -.19),
                      (t[16], 1.71, 1.32, .39, 1.07, .40, -.14), (k[3], 4.62, 1.36, .41, .96, -.41, -.09),
                      (t[17], 4.85, 1.06, .31, .92, .19, -.12))
            snaps = ((t[4], .25, .70), (l[3], 3.7, .58), (t[9], 3.22, .71), (r[4], 1.55, .78), (k[2], .03, .54))
        elif self.variant == 1:
            # 짧게 선 줄기가 둘로 벌어지고 아래 갈래 사이로 하늘이 크게 비친다
            t = self.form(v(0, -.31, 0), .445,
                          (.038, .12, -.02, .372), (.13, .46, .05, .313), (.25, 1.06, .14, .278),
                          (.31, 1.42, .18, .254), (.22, 1.91, .12, .246), (-.08, 2.48, .01, .231),
                          (-.39, 3.13, -.04, .213), (-.48, 3.74, .08, .181), (-.62, 4.18, .19, .169),
                          (-1., 4.63, .37, .16), (-1.16, 4.96, .52, .139), (-1.11, 5.41, .54, .127),
                          (-1.28, 5.92, .47, .119), (-1.24, 6.26, .31, .109), (-1.06, 6.59, .05, .092),
                          (-.97, 7.12, -.11, .078), (-1.08, 7.52, -.16, .061), (-.95, 7.87, -.25, .042), (-.64, 8.12, -.26, .023))
            r = self.form(t[7], .149, (.05, 3.67, -.08, .139), (.51, 4.04, -.18, .126),
                          (1.13, 4.29, -.19, .118), (1.55, 4.66, -.13, .102), (1.76, 5.03, .08, .093),
                          (1.70, 5.53, .39, .082), (1.85, 6.10, .51, .069), (2.31, 6.29, .59, .053), (2.65, 6.66, .56, .034))
            rr = self.form(r[4], .087, (2.06, 4.83, -.25, .073), (2.41, 4.91, -.36, .062),
                           (2.81, 4.89, -.49, .05), (3.21, 4.99, -.65, .041), (3.56, 5.16, -.84, .022))
            l = self.form(t[8], .13, (-1.14, 3.82, -.26, .101), (-1.67, 3.64, -.42, .093),
                          (-2.09, 3.55, -.46, .072), (-2.75, 3.52, -.71, .057), (-3.11, 3.68, -.86, .046), (-3.62, 3.81, -.98, .019))
            ll = self.form(t[14], .092, (-1.81, 6.51, .21, .079), (-2.14, 6.61, .12, .072), (-2.49, 6.52, -.13, .057),
                           (-2.85, 6.54, -.22, .041), (-3.09, 6.68, -.42, .023))
            ends = ((t, 1.14, .08), (r, 1.13, .0), (rr, 1., -.08), (l, 1.04, -.15), (ll, 1.09, -.18))
            shoots = ((r[2], 4.44, 2.31, .21, .97, .12, -.31), (r[3], 5.0, 1.68, .37, .89, .21, -.22),
                      (r[5], 1.71, 1.99, .26, .88, .25, -.21), (r[7], 5.1, 1.67, .31, 1.15, .22, -.11),
                      (rr[3], 1.45, 1.35, .49, .87, -.14, -.27), (t[9], 1.49, 2.21, .37, 1.01, -.17, -.12),
                      (t[10], 1.73, 2.45, .38, .97, .28, -.35), (t[11], 2.86, 1.99, .21, .84, -.16, -.23),
                      (t[11], 4.32, 2.26, .17, 1.08, -.21, -.27), (l[2], 2.11, 1.39, .17, .93, .14, -.28),
                      (l[4], 4.91, 1.12, .46, .75, .17, -.13), (t[13], 5.06, 2.48, .47, 1.06, .08, -.37),
                      (t[15], 1.44, 1.58, .27, 1.26, -.18, -.21), (t[16], .21, 1.61, .37, 1.07, .12, -.18),
                      (t[17], 3.01, 1.43, .15, 1.08, .11, -.19), (t[17], 4.75, 1.23, .32, .88, .18, -.09))
            snaps = ((t[5], 3.16, .66), (r[3], .33, .75), (t[9], 1.18, .67), (t[14], .04, .69), (ll[2], 5.03, .6))
        else:
            # 바람받이 소나무. 넓은 갈래가 오른쪽 골짜기 위로 뻗고 바람이 가린 쪽에 작은 덩이가 들린다
            t = self.form(v(0, -.42, 0), .508,
                          (.06, .11, .02, .413), (.16, .48, .06, .36), (.24, .87, .04, .336),
                          (.19, 1.20, .07, .312), (-.11, 1.63, .09, .301), (-.41, 2.08, .17, .27),
                          (-.48, 2.44, .22, .252), (-.42, 2.83, .164, .219),
                          (-.08, 3.22, .08, .191), (.11, 3.64, -.04, .183), (.09, 4.07, -.28, .157),
                          (-.22, 4.57, -.39, .14), (-.28, 5.15, -.4, .123), (-.08, 5.57, -.3, .102),
                          (.33, 5.98, -.25, .081), (.46, 6.44, -.16, .069), (.68, 6.72, .04, .055),
                          (1.12, 6.79, .04, .047), (1.53, 7.01, .13, .025))
            r = self.form(t[7], .175, (-.05, 2.78, .43, .143), (.47, 3.03, .67, .133), (.86, 3.15, .85, .121),
                          (1.25, 3.15, 1.04, .107), (1.81, 2.96, 1.28, .086), (2.17, 2.93, 1.5, .075),
                          (2.71, 2.97, 1.87, .056), (3.09, 3.11, 2.08, .039), (3.4, 3.29, 2.31, .021))
            rr = self.form(t[11], .13, (.51, 4.33, .04, .119), (1.02, 4.40, .51, .112),
                           (1.46, 4.49, .87, .087), (1.92, 4.59, 1.34, .073), (2.42, 4.58, 1.41, .054),
                           (2.86, 4.71, 1.43, .039), (3.41, 4.87, 1.71, .024))
            l = self.form(t[8], .161, (-.94, 3.18, .03, .139), (-1.32, 3.55, -.34, .115), (-1.76, 3.64, -.68, .103),
                          (-2.22, 3.63, -1.02, .088), (-2.61, 3.79, -1.43, .071), (-2.97, 3.99, -1.61, .043), (-3.26, 4.24, -1.69, .019))
            ll = self.form(l[2], .094, (-1.52, 3.96, -.39, .084), (-1.61, 4.41, -.28, .068),
                           (-1.95, 4.86, -.41, .057), (-2.42, 5.03, -.52, .045), (-2.75, 5.32, -.72, .026))
            k = self.form(t[14], .092, (-.57, 5.75, -.54, .076), (-.96, 6.02, -.73, .059), (-1.42, 6.17, -.81, .03))
            ends = ((t, 1.26, .02), (r, 1.04, -.17), (rr, 1.11, -.08), (l, 1., -.25), (ll, 1.14, -.19), (k, 1.05, .0))
            shoots = ((r[4], 1.41, 1.29, .311, .83, -.2, -.136), (r[5], -.11, 1.227, .254, .89, .13, -.11),
                      (r[7], .96, .89, .35, .78, .25, -.13), (rr[2], 1.71, 1.72, .44, .88, -.27, -.19),
                      (rr[4], -.68, 1.49, .33, .96, .08, -.38), (t[12], 5.11, 2.28, .29, 1.03, .38, -.17),
                      (t[13], 3.87, 1.86, .54, .97, .14, -.28), (t[11], 4.79, 2.65, .36, 1.08, .06, -.25),
                      (l[3], 2.32, 1.82, .31, .94, -.52, -.19), (l[4], 4.78, 1.22, .43, .78, -.13, -.16),
                      (ll[3], 1.99, 1.81, .32, .98, .06, -.15), (t[14], 1.71, 1.64, .42, .9, .13, -.16),
                      (t[15], .4, 1.95, .24, 1.19, .13, -.21), (t[16], 4.72, 1.75, .18, 1.07, -.09, -.22),
                      (t[17], 2.14, 1.49, .22, .99, -.17, -.26))
            snaps = ((t[6], 1.34, .74), (r[3], .21, .78), (t[11], 2.56, .74), (ll[2], 5.27, .46), (rr[2], .37, .82))
        self.roots(t[2], .39)
        for p, a, s in snaps:
            self.stob(p, a, s)
        for knots, s, turn in ends:
            d = knots[-1] - knots[-2]
            self.crown(knots[-1], s, atan2(d[2], d[0]), turn, .39 + .06 * (knots[-1][1] - 3.))
        for p, a, reach, pitch, scale, turn, sag in shoots:
            limb = self.arm(p, .029 + .023 * reach, a, pitch, reach, turn, sag, 3 if reach < 1.6 else 4)
            self.crown(limb[-1], scale, a + turn, self.arb.uniform(-.135, .07), .36 + .055 * (limb[-1][1] - 3.))

    def cluster(self, p, az, scale, up, light=.5):
        """가지 끝에서 셋으로 벌어진 다발."""
        rand = self.arb.uniform
        angle = rand(-.18, .19)
        for sign in (-1, 0, 1):
            phi = az + angle + sign * rand(.86, 1.24)
            rise = up + (-.1 if sign else .28)
            reach = scale * rand(.34, .66)
            span = scale * rand(.82, 1.06)
            reach *= 1.15 if sign else .93
            tip = p + rad(phi) * reach + Y * rise * scale
            mid = p + .47 * (tip - p) + Y * (.089 if self.kind in ('maple', 'cherry') else -.036)
            self.branch([p, mid, tip], [.027 * scale, .017, .007])
            self.crown(tip, span, phi, rise * .58, light + (-.065 if sign else .12) + rand(-.04, .08))

    def broad(self):
        """활엽수 넷. 수형 1은 가장 긴 가지의 반대쪽으로 기울고, 2는 낮은 가지가 길고 수관이 높은 다부진 나무다."""
        kind, form = self.kind, self.variant
        maple, cherry, oak, gold = (kind == k for k in ('maple', 'cherry', 'oak', 'gold'))
        slight = cherry and form == 1
        high, girth, stretch = HEIGHT[kind][form], GIRTH[kind], STRETCH[kind][form]
        trunk = [v(-.016, -.32, .04), v(.01, .08, .016)] + [v(x, high * .08333 * (i + 1), z) for i, (x, z) in enumerate(SHAFTS[kind][form])]
        radii = [girth * r for r in (1.48, 1.22, 1., .9, .8, .71, .63, .54, .48, .41, .34, .26, .18, .1)]
        self.branch(trunk, radii)
        self.roots(trunk[2], girth * 1.17)
        rand = self.arb.uniform
        toward = (0., .42, -.57)[form]
        for i, (level, a, extent, height) in enumerate(BOUGHS[kind]):
            a += toward + rand(-.2, .2)
            if form == 1:
                a = -a
            if form == 2 and i % 3 == 0:
                extent *= 1.17
            r = rand(.84, 1.13) * extent * stretch
            h = height * (high / 6.56 if gold else high / 6.13) + rand(-.26, .26)
            if maple:
                h += .12
            if slight and i < 2:
                h += .52
            if slight and i == 0:
                r *= .79
            p = trunk[level]
            thick = radii[level] * (.62 if i < 4 else .66)
            yaw = rand(-.27, .28)
            bend = .28 if maple else -.18 if oak else -.08
            rise = h - p[1]
            if i < 2:
                rise = max(rise, .61)
            n = 6 if i < 3 else 5
            limb = self.arm(p, thick, a, rise, r, yaw, bend, n=n)
            for k, sign in enumerate((-1, 1) if i % 2 else (1, -1)):
                base = limb[3 + 2 * k if n == 6 else 3 + k]
                az = a + yaw + sign * rand(.78, 1.38)
                reach = rand(.83, 1.56) * stretch
                step = rand(.07, .42) + (0 if maple else .31) + k * .16
                if gold:
                    step += .42
                if maple:
                    step *= .7
                twig = self.arm(base, thick * (.44 - .11 * k), az, step, reach, rand(-.28, .28), bend * .58, 3)
                if (i + k * 2 + form) % 7 == 5 and k == 1:
                    continue  # 뒤쪽 갈래 하나는 비워 하늘이 비친다
                size = rand(.69, .85) * (.9 if slight else 1.)
                if k == 1 and i > 1 and i % 2 == 0:
                    self.cluster(twig[-1], az, size, .15, .41 + .04 * i)
                else:
                    self.crown(twig[-1], size * 1.21, az, .05 if maple else .37, .39 + .03 * i)
                    self.stob(limb[1], a + 1.79, .41)
            scale = rand(.73, .97) * (.87 if slight else 1.)
            self.cluster(limb[-1], a + yaw, scale, .025 if maple else .29, .483 + .024 * i)
        self.cluster(trunk[-1], toward + 1.27, 1.03, .22, .73)
        for i in (3, 6, 9):
            self.stob(trunk[i], i * 2.613 + form * .511, rand(.39, .68))
