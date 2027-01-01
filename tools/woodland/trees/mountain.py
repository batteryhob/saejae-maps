"""물가와 골짜기의 세 나무(느티, 서어나무, 버들)의 수형 0~2.

줄기는 수형마다 마디를 손으로 정했고, 큰 가지는 난 마디·방향·길이·높이를 표로 적었다.
세 거리는 같은 마디와 수관 자리를 쓴다. 난수는 부르는 차례까지 그대로 두어야 같은 나무가 나온다.
"""
from math import cos, pi, sin, tau
from random import Random

import numpy as np

from wood import X, Y, Z, Surface, Wood, key, norm, unit, v

KINDS = ('zelkova', 'hornbeam', 'willow')

# 느티. 줄기의 마디 (x, y, z, 반지름)과 큰 가지마다 (난 마디, 방향, 길이, 끝의 높이, 옆으로 도는 몫, 수관의 크기)
ZELKOVA = (
    (((0, -.4, 0, .817), (.035, .12, .02, .72), (.09, .46, .04, .57), (.143, 1.04, .024, .487), (.199, 1.58, .071, .45),
      (.19, 1.89, .114, .449), (.126, 2.24, .09, .392), (.21, 2.49, .14, .319), (.395, 2.91, .263, .234)),
     ((4, .12, 4.87, 4.23, .17, 1.09), (5, 2.95, 4.41, 4.6, -.18, 1.14), (5, 4.51, 3.98, 5.63, .19, .956), (6, 1.48, 4.14, 5.39, .14, 1.02),
      (7, 2.24, 2.874, 6.11, .26, 1.02), (7, 5.52, 3.14, 6.43, .27, 1.004), (8, 3.96, 2.19, 7.01, -.16, .98), (8, .749, 1.67, 7.49, -.13, 1.06))),
    (((0, -.36, 0, .78), (-.012, .05, .07, .668), (-.14, .42, .14, .546), (-.243, .901, .207, .445), (-.43, 1.451, .234, .416),
      (-.71, 1.92, .201, .354), (-.769, 2.36, .274, .32), (-.91, 2.816, .39, .295), (-.85, 3.14, .49, .231)),
     ((4, 3.36, 4.38, 4.73, .19, 1.05), (5, .21, 3.726, 5.32, -.22, .96), (6, 2.012, 4.27, 5.61, .12, .95), (6, 4.536, 4.139, 5.91, -.32, 1.03),
      (7, 5.612, 3.212, 6.745, -.36, .914), (7, .876, 3.117, 7.42, .19, .971), (8, 2.96, 2.39, 7.65, .17, .986), (8, 4.66, 1.371, 8.255, -.27, .93))),
    (((0, -.4, 0, .852), (.046, .09, .05, .756), (.21, .41, .13, .61), (.42, .87, .159, .524), (.51, 1.221, .175, .479),
      (.61, 1.57, .196, .409), (.81, 1.874, .318, .347), (.98, 2.285, .45, .258), (1.069, 2.62, .50, .217)),
     ((4, 3.17, 4.982, 4.25, -.17, 1.056), (4, 4.87, 3.269, 4.5, -.35, .98), (5, .21, 4.738, 4.577, -.28, 1.005), (6, 1.69, 3.97, 5.33, .16, .945),
      (7, 2.85, 4.061, 5.98, -.19, 1.16), (7, 5.341, 3.65, 5.86, .13, 1.063), (8, .771, 2.788, 6.78, -.31, 1.03), (8, 3.216, 1.58, 7.51, .313, 1.05))))

# 서어나무. 키와 굵기, 높이를 열넷으로 나눈 줄기의 (x, z), 가지마다 (난 마디, 방향, 길이, 오름)
HORNBEAM = (
    (8.279, .311, ((.02, .07), (.17, .18), (.114, .23), (-.017, .301), (-.131, .276), (-.13, .185), (.097, .086),
                   (.188, .017), (.133, -.09), (.331, -.12), (.491, -.25), (.361, -.14), (.154, .027), (.234, .177)),
     ((5, .18, 2.344, .63), (5, 3.21, 2.046, .92), (6, 4.76, 2.04, 1.37), (7, 1.72, 2.147, 1.11), (7, 2.77, 2.676, 1.62), (8, .527, 2.434, 1.87),
      (9, 5.15, 1.93, 2.06), (10, 2.08, 1.988, 1.394), (11, 3.715, 1.741, 1.496), (12, .877, 1.47, 1.72), (13, 5.11, 1.188, 1.19))),
    (7.41, .36, ((-.107, .023), (-.218, .17), (-.294, .129), (-.401, .197), (-.441, .351), (-.603, .29), (-.711, .18),
                 (-.769, .071), (-.681, .013), (-.843, -.13), (-1.107, -.187), (-1.156, -.244), (-1.28, -.178), (-1.59, .07)),
     ((4, 3.24, 2.33, .61), (5, .49, 2.107, 1.41), (6, 4.621, 2.364, 1.062), (6, 2.27, 2.888, 1.39), (7, 5.882, 2.437, 1.236), (8, 3.34, 2.104, 1.68),
      (8, 1.138, 2.63, 1.981), (9, 4.86, 2.143, 1.929), (10, .494, 2.013, 1.634), (11, 2.12, 1.569, 1.827), (12, 4.066, 1.492, 1.048))),
    (8.51, .33, ((.071, -.06), (.249, -.081), (.38, -.14), (.335, -.266), (.491, -.37), (.617, -.405), (.633, -.29),
                 (.84, -.176), (.963, -.13), (.911, .08), (.817, .18), (.919, .267), (1.041, .371), (1.09, .427)),
     ((5, .233, 2.19, 1.119), (5, 3.02, 2.511, 1.068), (6, 1.398, 2.16, 1.7), (7, 4.922, 2.124, 1.321), (8, 2.611, 2.535, 1.819), (8, .172, 2.046, 1.968),
      (9, 3.613, 2.011, 1.874), (10, 1.38, 1.965, 2.112), (11, 5.27, 1.763, 2.039), (12, 2.04, 1.193, 1.592))))

# 버들. 줄기의 마디와 가지마다 (난 마디, 방향, 길이, 끝의 높이)
WILLOW = (
    (((0, -.36, .0, .621), (-.04, .11, .021, .517), (-.16, .471, .054, .416), (-.42, .908, .067, .37),
      (-.576, 1.41, .11, .306), (-.577, 1.984, .13, .27), (-.718, 2.583, .312, .163), (-.651, 3.263, .491, .12)),
     ((3, .16, 3.47, 3.76), (4, 3.24, 3.45, 3.724), (4, 1.821, 2.649, 4.358), (5, 4.862, 3.221, 4.518),
      (6, 2.35, 2.388, 4.953), (6, .988, 2.821, 5.392), (7, 3.975, 2.147, 5.536), (7, 6.109, 1.269, 6.041))),
    (((0, -.31, 0, .59), (.031, .07, .02, .52), (.132, .438, .098, .421), (.235, .871, .167, .346),
      (.521, 1.203, .251, .31), (.842, 1.586, .314, .273), (1.21, 2.125, .36, .179), (1.453, 2.757, .279, .124)),
     ((3, 3.176, 2.3, 3.097), (4, .161, 3.751, 3.842), (5, 1.892, 2.971, 4.07), (6, 4.717, 2.99, 4.327),
      (6, .85, 2.631, 4.791), (7, 2.897, 2.014, 5.212), (7, 5.681, 2.421, 5.31))),
    (((0, -.39, .0, .711), (.049, .061, .02, .616), (.03, .418, .077, .496), (-.169, .811, .211, .378),
      (-.387, 1.266, .363, .321), (-.444, 1.828, .479, .259), (-.39, 2.433, .592, .213), (-.45, 3.104, .591, .138)),
     ((2, .268, 3.919, 3.804), (3, 3.182, 3.18, 3.94), (4, 4.876, 3.419, 4.485), (5, 1.472, 2.971, 5.073), (5, .32, 3.048, 4.933),
      (6, 2.957, 2.669, 5.116), (6, 5.568, 2.415, 5.701), (7, 4.126, 1.881, 5.933), (7, 1.065, 1.497, 6.249))))

# 수형마다 남길 뿌리. 둘레에 아홉, 일곱, 여섯을 적고 여기 든 차례의 것만 그린다. zelkova와 hornbeam은 뺀 수가 3의 배수여야 한다(woodland.py의 ROOTS)
ROOTS = {'zelkova': ((2, 6, 8), (2, 5, 8), (2, 5, 7)), 'hornbeam': ((1, 2, 4, 6), (0, 1, 3, 5), (1, 3, 4, 6)),
         'willow': ((0, 2, 3, 5), (0, 2, 4), (1, 2, 3, 5))}


def rad(a):
    return X * cos(a) + Z * sin(a)


def mix(a, b, t):
    return a + (b - a) * t


def cubic(a, b, c, d, t):
    return a * (1 - t) ** 3 + 3 * b * t * (1 - t) ** 2 + 3 * c * t * t * (1 - t) + d * t ** 3


class Tree(Wood):
    THIN = (.018, .099, .275)  # 거리마다 이보다 가늘면 띠로 그린다
    TUBES = ((.24, (14, 9, 5)), (.105, (10, 6, 4)), (.039, (7, 4, 3)), (0., (4, 3, 3)))  # 이보다 굵으면 거리마다 이만큼 모난 관이다

    def __init__(self, kind, form, lod):
        super().__init__(lod)
        self.kind, self.variant = kind, form
        self.code = KINDS.index(kind)
        self.tone = (.13, .495, .859)[self.code]  # 수피 셰이더가 수종을 읽는 R
        self.BROAD = (1.09, 1.15, 1.32)[lod]
        if kind == 'zelkova':
            # 느티의 굵은 팔은 먼 그물에서도 둥글다. 납작한 띠는 눈이 얹힐 윗면이 없어 고르게 어둡다
            self.THIN = (.018, .099, .137)
        self.seed = 98843 + 773 * self.code + 211 * form
        self.shape = Random(self.seed).uniform
        self.grain = Random(self.seed + 1836).uniform
        self.leaf = Surface()
        self.crowns, self.whips = [], []
        getattr(self, kind)()
        for j, crown in enumerate(self.crowns):
            self.tuft(*crown, j)
        for j, whip in enumerate(self.whips):
            self.pendants(*whip, j)
        self.build()

    @property
    def surfaces(self):
        return (('gorge_bark', self.wood), (self.kind, self.leaf))

    # ---- 줄기 ----

    def spin(self, limb):
        """골의 위상. 관으로 그리는 가지마다 난수를 하나씩 쓴다."""
        return self.grain(-1.67, 1.67) if limb.root or limb.size >= self.THIN[self.lod] else 0.

    def style(self, limb):
        if limb.root or limb.size >= self.THIN[self.lod]:
            return 'tube'
        return 2 if limb.size > (.10 if self.lod == 2 else .038) else 1

    def sides(self, limb):
        if limb.root:
            return (6, 3, 3)[self.lod]
        if self.slim(limb):
            return 3
        return next(n for least, n in self.TUBES if limb.size > least)[self.lod]

    def slim(self, limb):
        return self.kind == 'zelkova' and self.lod == 2 and limb.size < .275

    def aim(self, way):
        return X if abs(way[0]) < .87 else Z

    def turn(self, way, normal):
        return np.cross(normal, way)

    def course(self, limb, fine=False):
        pts, radii = self.path(limb)
        if self.slim(limb):
            # 세 모로 그리면 가늘어 보이는 만큼 넓힌다. 줄기를 이어받은 첫 고리는 줄기의 굵기 그대로다
            radii = [r * (1. if limb.leads and not i else 1.153) for i, r in enumerate(radii)]
        last = len(pts) - 1
        line = ([limb.host.p[-2]] if limb.leads else [pts[0]]) + list(pts) + ([limb.lead.p[1]] if limb.lead else [pts[-1]])
        rings, run = [], 0.
        for i in range(last):
            a, b = pts[i], pts[i + 1]
            length = norm(b - a)
            div = 1
            if self.lod == 0 and not limb.root and limb.size > .073:
                div = min(5, max(2, int(length / .29) + 1))
            elif self.lod == 1 and limb.size > .29:
                div = min(2, max(1, int(length / .56) + 1))
            if div == 1 and not limb.root:
                div = self.cuts(line, i, radii[i])
            c = a + unit(b - line[i]) * length * .33
            d = b - unit(line[i + 3] - a) * length * .33
            steps = 12 if fine else div
            for k in range(steps):
                t = k / steps
                at = a + (b - a) * t if div == 1 else cubic(a, c, d, b, t)
                # 마디 사이가 살짝 조인다
                rings.append((at, mix(radii[i], radii[i + 1], t) * (1. - .034 * sin(pi * t)), run + t * length))
            run += length
        rings.append((pts[-1], radii[-1], run))
        return rings

    def skin(self, limb, angle, n, lateral, at, centre):
        # 서어나무의 골은 줄기를 따라 천천히 돈다. 좁은 둘째 골이 근육 사이의 홈이 된다
        h = angle * 4 + limb.phase + at * .96 + sin(at * 1.76) * .40
        l = angle * 3 - limb.phase * .7 - at * .61
        amp = (.057, .145, .084)[self.code] * (1.19 if centre[1] < .8 else 1.)
        ribs = amp * (sin(h) + .46 * sin(l))
        return 1. + ribs, unit(n - lateral * amp * (2.5 * cos(h) + .81 * cos(l))), .5 + ribs * 2.35

    def dot(self, limb, sf, p, n, u, at, r, b):
        return sf.add(p, n, u, at * .57, self.tone, r * 3.4, b)

    def thread(self, limb, sf, p, n, sign, i, r):
        return sf.add(p, n, .5 + .25 * sign, .14 * i, self.tone, r * (1.09 + .057 * self.lod) * 3.4, .51)

    def roots(self, foot, width):
        if self.lod == 2:
            return  # far_roots.gd가 중경의 뿌리를 옮긴다
        rand = Random(self.seed + 65).uniform
        count = (9, 7, 6)[self.code]
        for j in range(count):
            angle = tau * j / count + rand(-.14, .11)
            d = rad(angle)
            span = width * rand(2.1, 3.54)
            r = width * rand(.231, .418)
            self.branch([foot + width * d * .25, foot * .34 + d * width * .71 + Y * .08,
                         d * span * .61 + Y * .053, rad(angle + .08) * span * .89 - Y * .061,
                         rad(angle + .18) * span - Y * .25],
                        [r * 1.21, r, r * .636, r * .281, .008], root=True)
            if j not in ROOTS[self.kind][self.variant]:
                self.limbs.pop()  # 적기만 하고 그리지 않는다. 쓰는 난수가 그대로라 남은 뿌리와 가지가 바뀌지 않는다

    def form(self, rows):
        return self.branch([v(*r[:3]) for r in rows], [r[3] for r in rows])

    def twig(self, p, d, radius=.042, arch=.085):
        mid = p + d * .47 + Y * arch
        return self.branch([p, mid, p + d], [radius, radius * .67, .006])[-1]

    def crown(self, foot, size, a, tilt, tone):
        self.load[key(foot)] = .014 * size * self.spread
        self.crowns.append((foot, size, a, tilt, tone))

    @property
    def spread(self):
        return (1.124, 1.228, 1.089)[self.code]

    # ---- 잎 ----

    def card(self, start, end, roll, width, normal, light, grain, bow=0., ribbon=False, primary=True):
        """잎 그림 한 장. 아래 가운데가 가지의 마디에 닿는다."""
        assert key(start) in self.seat, '가지에서 떨어진 잎'
        axis = unit(end - start)
        flat = unit(np.cross(axis, Y if abs(axis[1]) < .94 else X))
        front = np.cross(flat, axis)
        across = flat * cos(roll) + front * sin(roll)
        front = np.cross(across, axis)
        sf = self.leaf
        for t in ((0., .49, 1.) if bow else (0., 1.)):
            centre = mix(start, end, t) + front * bow * sin(pi * t)
            for u in (-.5, .5):
                n = unit(normal + across * u * .65 + axis * .189 * t)
                sf.add(centre + u * across * width, n, u + .5, t, light + .13 * t, grain, t,
                       (.4 if primary else .11) if ribbon else (1. if primary else .66))
            k = len(sf.points)
            if t:
                sf.quad(k - 4, k - 3, k - 1, k - 2)

    def tuft(self, p, s, a, tilt, tone, j):
        """잎 한 다발. 바깥 잎 세 장은 세 거리가 함께 쓰고, 가까울수록 사이를 채운다."""
        lod = self.lod
        s *= self.spread
        f = Random(self.seed + 31179 + j * 103).uniform
        stain = f(.08, .955)
        tips = []
        for i in range(3):
            az = a + (i - 1) * 2.086 + f(-.181, .194)
            u = rad(az)
            slope = tilt + (.16, .565, -.181)[i] + f(-.319, .248)
            tip = p + unit(u + Y * slope) * s * f(1.214, 1.346)
            self.card(p, tip, (.946, -1.23, .037)[i] + f(-.288, .216), s * f(1.677, 1.783),
                      unit(Y + u * .779), tone + f(-.082, .054), stain)
            tips.append((az, u, slope, tip))
        if lod == 2:
            return
        for i, (az, u, pitch, tip) in enumerate(tips):
            edge = rad(az + 1.013)
            shoulder = unit(edge + Y * (pitch * .471 + f(-.116, .413)))
            self.card(p, p + shoulder * s * 1.065, (.121, .938, -.737)[i], s * 1.262, unit(Y + edge * .728),
                      tone - .009, stain, primary=False)
            if lod == 1:
                continue
            base, mid = mix(p, tip, .501), mix(p, tip, .297)
            self.branch([p, mid, base], [.014 * s, .011 * s, .004])
            for k in range(6):
                root = base if k > 1 else mid
                ray = rad(az + (k - 2.37) * .696 + f(-.44, .36))
                direction = unit(ray + Y * (pitch * .476 + f(-.61, .547)))
                length = s * f(.481, .716)
                self.card(root, root + direction * length, (-1.18, .32, 1.21, -.19, .817, -.36)[k] + f(-.4, .39),
                          length * f(1.1, 1.443), unit(Y + ray * .68 + u * .36), tone + f(-.172, .081), stain,
                          bow=length * .111 if k == 1 else 0., primary=False)

    def pendants(self, p, s, az, span, tone, j):
        """늘어진 버들가지 셋. 세 거리가 같은 줄을 쓰고 가까울수록 잎을 더 단다."""
        f = Random(self.seed + 40257 + 211 * j).uniform
        stain = f(.08, .955)
        spread = rad(az + pi * .5)
        for i in range(3):
            offset = (.0, -.771, .696)[i]
            end = p + s * rad(az + offset) * f(.263, .54) + spread * s * offset * .624
            fall = span * f(.723, 1.235)
            swing = rad(az + f(-1.31, 1.24)) * s * .198
            pole = mix(p, end, .67) + Y * .189
            bottom = end + swing - Y * fall
            n = unit(Y + rad(az + offset) * .73)
            self.card(p, bottom, (.916, -.633, .13)[i] + .19 * offset, s * 1.113, n, tone - .086, stain, ribbon=True)
            if self.lod == 2:
                continue
            self.branch([p, pole], [.012, .003])
            self.card(pole, mix(pole, bottom, .964), (-.468, .87, -.893)[i] + .41 * offset,
                      s * .835, n, tone - .116, stain, bow=.183 * s, ribbon=True, primary=False)
            if self.lod == 1:
                continue
            tip = mix(pole, bottom, .493) + swing * .31
            self.branch([pole, tip], [.007, .003])
            self.card(tip, bottom + spread * (i - 1) * .177, (-.233, 1.37, .319)[i], s * .71, n, tone - .014,
                      stain, bow=.13 * s, ribbon=True, primary=False)

    # ---- 뼈대 ----

    def zelkova(self):
        """느티. 넓은 밑동 위에서 갑자기 갈라진 굵은 팔이 서서 나가다 눕는다. 부챗살 사이로 하늘이 비친다."""
        form, f = self.variant, self.shape
        rows, boughs = ZELKOVA[form]
        shaft = self.form(rows)
        self.roots(shaft[2], (.57, .53, .607)[form])
        for j, (k, a, length, level, turn, size) in enumerate(boughs):
            root = shaft[k]
            d, across = rad(a), rad(a + pi * .5)
            rise = level - root[1]
            arm = [root]
            for t in (.167, .366, .591, .825, 1.):
                x = t * t * .534 + .466 * t + sin(t * tau) * .054 * cos(j * 2.7 + form)
                y = t + .097 * sin(t * pi) + .06 * sin(t * pi * 2.) + sin(t * pi) * .093 * sin(1.374 * j + form)
                z = x * turn + .047 * sin(t * pi * 2.) + .118 * sin(t * pi) * cos(j * 1.893)
                arm.append(root + d * length * x + Y * rise * y + across * length * z)
            width = .229 - .012 * j + (.026 if j == 0 else .0)
            self.branch(arm, [width * q for q in (1., .817, .668, .436, .247, .086)])
            # 옆 갈래는 바깥쪽에서만 난다. 안쪽은 맨 가지로 남는다
            for h, (near, side) in enumerate(((3, 1), (4, -1))):
                p = arm[near]
                az = a + turn + side * f(.73, 1.13)
                span = f(1.12, 1.69) * size
                up = (.261 if h else .757) + f(-.337, .307) + .354 * sin(2.435 * j + form)
                u = p + rad(az) * span + Y * up
                q = mix(p, u, .56) + Y * (.17 if h else .124)
                self.branch([p, q, u], [width * (.36 if h else .49), .031, .007])
                self.crown(u, size * f(.763, 1.04), az, .03, .35 + .077 * (u[1] - 3.))
                bud = self.twig(q, rad(az - side * 1.19) * size * f(.61, .95) + Y * f(.25, .48), .026, .057)
                self.crown(bud, size * .791, az - side * .72, .153, .351 + .077 * (bud[1] - 3.))
            self.crown(arm[-1], size, a + turn, .156, .395 + .072 * (level - 3.))
            end = self.twig(arm[-2], Y * f(.771, 1.21) - d * f(.157, .547), .039)
            self.crown(end, size * .806, a - .59, .163, .47 + .065 * (level - 3.))

    def hornbeam(self):
        """서어나무. 근육처럼 골진 굽은 외줄기에 낮은 가지가 처졌다가 들린다. 수관은 높은 달걀꼴이다."""
        form, f = self.variant, self.shape
        height, radius, axes, boughs = HORNBEAM[form]
        stem = [v(.0, -.31, .0), v(.01, .097, .012)] + [v(x, height * (i + 1) / 14, z) for i, (x, z) in enumerate(axes)]
        self.branch(stem, [radius * q for q in (1.55, 1.31, 1., .89, .8, .727, .67, .574, .49, .41, .31, .248, .199, .139, .103, .059)])
        self.roots(stem[2], radius * 1.223)
        if form == 2:
            # 낮은 데서 갈라진 버금 줄기가 나란히 솟는다
            second = [stem[4], v(-.17, 2.477, -.54), v(-.647, 3.363, -.613), v(-.871, 4.06, -.79),
                      v(-1.12, 4.895, -.57), v(-1.298, 5.91, -.625), v(-1.442, 6.73, -.791)]
            self.branch(second, [.187, .141, .125, .11, .08, .063, .023])
            for j in (2, 4, 5, 6):
                az = 3.36 + (-1 if j % 2 else 1) * f(.16, .76)
                u = self.twig(second[j], rad(az) * f(.821, 1.55) + Y * f(.21, 1.19), .06, -.14)
                self.crown(u, .936, az, -.08, .41 + .04 * (u[1] - 4.))
        for j, (k, a, length, rise) in enumerate(boughs):
            p, d = stem[k], rad(a)
            turn = rad(a + pi * .5) * f(-.331, .316)
            arm = [p]
            for t in (.27, .564, .772, 1.):
                lift = rise * t - (.262 if j < 4 else .076) * sin(t * pi) + .153 * sin(t * tau) * sin(2.4 * j)
                arm.append(p + d * t * length + Y * lift + turn * (t + .4 * sin(t * 5.)))
            thick = .118 - .006 * j
            self.branch(arm, [thick * q for q in (1., .688, .435, .291, .089)])
            self.crown(arm[-1], f(.783, .981), a, -.138, .32 + .04 * (arm[-1][1] - 3.))
            for h, sign in enumerate((-1, 1)):
                angle = a + sign * f(.944, 1.471)
                off = rad(angle) * f(.658, 1.017) + Y * (f(-.291, .71) + .493 * sin(j * 2.914 + h * 3.013 + form))
                bud = self.twig(arm[2 + h], off, .036, -.113)
                self.crown(bud, f(.762, .956), angle, -.147, .321 + .056 * (bud[1] - 3.))
            if j % 3 == 2:
                bud = self.twig(arm[1], Y * .92 - d * .32, .037, .034)
                self.crown(bud, .941, a, .135, .322 + .052 * (bud[1] - 3.))
        for j in range(4):
            angle = tau * j / 4 + f(-.121, .299)
            end = self.twig(stem[-2], rad(angle) * .867 + Y * f(.52, .866), .035, .188)
            self.crown(end, .841, angle, .32, .685)
        self.crown(stem[-1], 1.04, .41, .4, .694)

    def willow(self):
        """버들. 물가로 기운 줄기가 갈라지고, 활처럼 굽은 가지의 짧은 곁가지에서 긴 잔가지가 늘어진다."""
        form, f = self.variant, self.shape
        rows, boughs = WILLOW[form]
        stem = self.form(rows)
        self.roots(stem[2], .532)
        for j, (k, az, span, y) in enumerate(boughs):
            p, out = stem[k], rad(az)
            curve = rad(az + pi * .5) * f(-.523, .624)
            arm = [p]
            for t in (.185, .347, .569, .779, 1.):
                delta = out * span * (.61 * t + .39 * t * t) + curve * (sin(pi * t) + t * .16)
                arm.append(p + delta + Y * ((y - p[1]) * (t + .27 * sin(pi * t)) + .20 * sin(t * pi)))
            thick = .189 - .0131 * j
            self.branch(arm, [thick * u for u in (1., .81, .626, .402, .228, .088)])
            self.crown(arm[-1], .852, az, .07, .39 + .061 * j)
            self.whips.append((arm[-1], 1., az, f(1.85, 2.974), .38 + .054 * j))
            for h, sign in enumerate((1, -1)):
                a = az + sign * f(.641, 1.367)
                bud = self.twig(arm[3 + h], rad(a) * f(.877, 1.381) + Y * f(.137, .669), .066, .193)
                self.crown(bud, .766, a, .11, .372 + .049 * j)
                self.whips.append((bud, .92, a, f(1.694, 3.121), .388 + .054 * j))
            a = az + 1.655
            u = self.twig(arm[3], rad(a) * .631 + Y * .723, .042, .125)
            self.crown(u, .836, a, .284, .547 + .026 * j)
