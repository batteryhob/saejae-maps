"""Refit the pavilion's four tiled faces, round rafter tails and gables to the gate scan."""

from common import X, Y, Z, beam, face, math, np, path, pi, push, rnd, tube, unit, vec

# Measured in pitches: front/back 48 columns, returns 24. Eave lift is
# independent of the fall, so a course meets the same point on both hips.
T, L, H = 12, 12, 3
PX, PZ = 0.924 * 18 / (T + L), 0.451 * 18 / T
M = PZ / 0.22
BASE = 0.867712 * 18
# 40th percentile of the top surface of the Higgsfield scan. Take points
# |x| < .3, y > .337 and ||z|-knot| < .009. Keep measured sections here
# so regeneration does not require the 90,000-triangle working mesh.
knots = np.arange(0.047, 0.425, 0.0175)
centres = [
    0.6527695655822754,
    0.6369070410728455,
    0.6178674697875977,
    0.5996315479278564,
    0.5859506845474243,
    0.569317352771759,
    0.554576289653778,
    0.5407678484916687,
    0.5261242985725403,
    0.5116837501525879,
    0.497049081325531,
    0.48287495970726013,
    0.46893287897109986,
    0.45698994398117065,
    0.44521188735961914,
    0.42811721563339233,
    0.4170832455158234,
    0.39920157194137573,
    0.3866422176361084,
    0.3691732585430145,
    0.3552512228488922,
    0.346623033285141,
]
profile = np.poly1d(np.polyfit(knots, centres, 3))


# Average away the original tilt. Eave lift is measured along both corners.
def point(side, s, t, u, dy=0):
    width = t if side else max(t, H) + L
    edge = abs(u / width)
    a = t / T
    lift = (0.010 * edge**2 + 0.047 * edge**6) * (0.285 + 0.715 * a)
    fall = profile(t * PZ / 18.0) - 0.009 + 0.034 * a**5
    h = BASE + 18 * (fall + lift) + dy * M
    if side:
        return vec(s * (t + L) * PX, h, u * PZ)
    return vec(u * PX, h, s * t * PZ)


def underside(side, s, t, u):
    p = point(side, s, t, u)
    edge = abs(u / (t if side else max(t, H) + L))
    p[1] = BASE + 18 * (0.324 - 0.008 * (t / T) ** 2 + 0.057 * edge**6 * (t / T) ** 3)
    return p


def cap(node, center, normal, r, tint, scale=M):
    a = unit(normal) * scale
    for start, end, rad, tone, ns in [
        (-0.010, 0.015, 1.0, 1.0, 12),
        (0.014, 0.022, 0.75, 0.66, 10),
        (0.020, 0.025, 0.39, 1.0, 8),
    ]:
        tube(
            node,
            "Giwa",
            [center + a * start, center + a * end],
            r * scale * rad,
            np.array(tint) * tone,
            ns,
        )


def covers(side, s, *, begin_at=None, point=point, underside=underside, T=T, L=L, H=H, M=M):
    """Tile a slope, optionally starting at the exposed course of a lower roof.

    T is the eave row, L the half ridge run before the hip, H its gable break.
    H=T on a gabled roof without hips. M scales the shared joinery sections.
    """
    def pos(t, u, h=0):
        return point(side, s, t, u, h)

    reach = T if side else T + L
    begin = max(H if side else 0, begin_at or 0)
    if begin >= T:
        return
    outward = (X if side else Z) * s

    def w(t):
        return t if side else max(H, t) + L

    for i in range(begin, T):
        a, b = w(i), w(i + 1)
        for j in range(-b, b):
            j0 = max(-a, min(a, j))
            j1 = max(-a, min(a, j + 1))
            pair = [(i, j0), (i + 1, j), (i + 1, j + 1)] + ([(i, j1)] if j0 != j1 else [])
            if (side and s == 1) or (not side and s == -1):
                pair = pair[::-1]
            col = rnd(0.685, 0.78)
            uv = [[p * 0.148, t * 0.106] for t, p in pair]
            cc = [[col * (1.025 if t == i else 0.93)] * 3 for t, p in pair]
            ff = [[0, 1, 2]] + ([[0, 2, 3]] if len(pair) == 4 else [])
            push("Pantiles", "Giwa", [pos(t, p) for t, p in pair], uv, cc, ff)
            face("Soffits", "Pine", [underside(side, s, t, p) for t, p in pair[::-1]], 0.69)
        if i % 2 == 0 and i > 0:
            p = [pos(i, j, 0.003) for j in range(-a, a + 1)]
            path(
                "TileLaps",
                "Giwa",
                p,
                M * np.array([(-0.013, -0.009), (0.012, -0.009), (0.009, 0.007), (-0.009, 0.007)]),
                0.72,
            )

    def strip(name, m, h, back, cross, tint):
        pts = [pos(T, u, h) - outward * back * M for u in range(-reach, reach + 1)]
        path(name, m, pts, M * np.array(cross), tint)

    strip(
        "Fascia",
        "Giwa",
        -0.052,
        0,
        [(-0.024, -0.081), (0.024, -0.081), (0.024, 0.043), (-0.024, 0.043)],
        0.78,
    )
    strip(
        "Eaves",
        "Celadon",
        -0.104,
        0.084,
        [(-0.05, -0.066), (0.05, -0.066), (0.05, 0.047), (-0.05, 0.047)],
        0.93,
    )
    strip(
        "Eaves",
        "Maru",
        -0.159,
        0.077,
        [(-0.047, -0.014), (0.047, -0.014), (0.047, 0.014), (-0.047, 0.014)],
        0.91,
    )
    for u in range(1 - reach, reach):
        start = max(begin, abs(u) if side else (0 if abs(u) <= H + L else abs(u) - L))
        ts = [start]
        for t in range(T - 2, start, -2):
            if t - 0.27 > start:
                ts.extend((t - 0.27, t - 0.045, t + 0.031))
        ts = sorted(ts) + [T + 0.135]
        pts = [pos(t, u, 0.004) for t in ts]
        prof = []
        for t in ts:
            flare = 1.17 if abs(math.remainder(t + 0.045, 2.0)) < 0.003 else 1.0
            r = 0.059 * flare * M
            prof.append(
                [(r * math.cos(ang), r * math.sin(ang)) for ang in np.linspace(-0.20, pi + 0.20, 7)]
            )
        tint = rnd(0.924, 1.0)
        path(
            "Giwa",
            "Giwa",
            pts,
            prof,
            lambda i, n, tint=tint, ts=ts: tint
            * (0.695 if abs(math.remainder(ts[i] - 0.031, 2.0)) < 0.01 else 1.0),
            caps=True,
            scale=1.05,
        )
        cap("Maksae", pts[-1], outward, 0.061, vec(1, 0.984, 0.96), scale=M)
    for i in range(-reach + 1, reach, 2):

        def tip(t, d, i=i):
            return underside(side, s, t, i * w(t) / reach) - d * Y * M

        p0 = tip(T, 0.086) - outward * 0.045 * M
        span = min(5.0, T - begin)
        p1 = tip(T - 0.56 * span, 0.073)
        p2 = tip(T - span, 0.102)
        tube("Rafters", "Pine", [p2, p1, p0], 0.084 * M, 0.80, 10)
        tube(
            "RafterEnds",
            "Maru",
            [p0 - outward * 0.012 * M, p0 + outward * 0.025 * M],
            0.075 * M,
            1.0,
            10,
        )
        tube(
            "RafterEnds",
            "Maru",
            [p0 + outward * 0.024 * M, p0 + outward * 0.029 * M],
            0.056 * M,
            1.0,
            10,
        )


def shaped(p, r, *, M=M):
    r *= M
    path(
        "Ridges",
        "Giwa",
        p,
        np.array(
            [
                [-0.093, -0.064],
                [0.093, -0.064],
                [0.101, 0.014],
                [0.079, 0.045],
                [0.073, 0.099],
                [0.051, 0.138],
                [0, 0.152],
                [-0.051, 0.138],
                [-0.073, 0.099],
                [-0.079, 0.045],
                [-0.101, 0.014],
            ]
        )
        * r,
        0.88,
    )
    path(
        "Ridges",
        "Giwa",
        [q + Y * r * 0.029 for q in p],
        np.array([[-0.104, -0.010], [0.104, -0.010], [0.104, 0.009], [-0.104, 0.009]]) * r,
        1.0,
    )


def ridges():
    for s in (-1, 1):
        xx = s * ((L + H) * PX - 0.06)
        width = PZ * H
        for i in range(-5, 6):
            z = i * width / 5.5
            top = point(False, 1, abs(z) / PZ, H + L)[1]
            bot = point(True, 1, H, z / PZ)[1] - 0.29
            if top > bot:
                beam(
                    "Gables",
                    "Pine",
                    (xx, (top + bot) * 0.5, z),
                    (0.096 * M, top - bot, width / 5.5),
                    rnd(0.74, 0.95),
                )
        eave = point(True, 1, H, 0)[1]
        beam("Gables", "Pine", (xx, eave + 0.025, 0), (0.148 * M, 0.084 * M, 2 * width), 0.93)
        beam("Gables", "Maru", (xx, eave + 0.164, 0), (0.156 * M, 0.019 * M, 1.96 * width), 0.96)
        beam("Gables", "Celadon", (xx, eave + 0.78, 0), (0.146 * M, 1.65, 0.101 * M), 0.91)
        for sign in (-1, 1):
            p = [point(False, sign, t, s * (L + H), -0.025) for t in np.linspace(0, H, 9)]
            path(
                "Gables",
                "Celadon",
                [q - Y * 0.095 * M for q in p],
                M * np.array([(-0.085, -0.05), (0.085, -0.05), (0.085, 0.04), (-0.085, 0.04)]),
                0.81,
            )
            for q in p[1:-1:2]:
                tube(
                    "GableEnds",
                    "Maru",
                    [q - Y * 0.123 * M, q - Y * 0.123 * M + s * X * 0.12 * M],
                    0.052 * M,
                    0.96,
                    9,
                )
            shaped([q + Y * 0.05 * M for q in p], 0.89)
            p = [point(False, sign, t, s * (L + t), 0.007) for t in np.linspace(H, T + 0.19, 23)]
            p[-1][1] += 0.051 * M
            shaped(p, 1.05)
            cap("HipEnds", p[-1] + Y * 0.053 * M, s * X + sign * Z, 0.113, 1.0)
            so = [underside(False, sign, t, s * (L + t)) - Y * 0.13 for t in np.linspace(H, T, 17)]
            path(
                "HipWood",
                "Pine",
                so,
                M * np.array([(-0.074, -0.068), (0.074, -0.068), (0.074, 0.05), (-0.074, 0.05)]),
                0.96,
            )
            for i in range(H):
                pts = [
                    point(False, sign, t, s * (L + H), h)
                    for t, h in [(i, 0.0), (i + 1, 0.0), (i + 1, -0.180), (i, -0.180)]
                ]
                if np.cross(pts[1] - pts[0], pts[2] - pts[0])[0] * s < 0:
                    pts.reverse()
                face("Gables", "Pine", pts, 0.88)
            # Close the tiny stepped join at the bargeboard, behind its timber covering.
            pts = [
                underside(False, sign, 0, s * (L + H)),
                underside(False, sign, H, s * (L + H)),
                underside(True, s, H, 0),
            ]
            if np.cross(pts[1] - pts[0], pts[2] - pts[0])[1] > 0:
                pts.reverse()
            face("Soffits", "Pine", pts, 0.68)
    p = [point(False, 1, 0, t, 0.006) for t in np.linspace(-L - H - 0.52, L + H + 0.52, 49)]
    for q in p:
        q[1] += 0.70 * (abs(q[0]) / ((L + H + 0.52) * PX)) ** 8
    shaped(p, 1.7)
    for s, q in [(-1, p[0]), (1, p[-1])]:
        cap("RidgeEnds", q + Y * 0.091 * M, X * s, 0.163, 1)
        tube(
            "RidgeEnds",
            "Giwa",
            [
                q + Y * 0.072 * M,
                q + Y * 0.192 * M + X * 0.043 * M * s,
                q + Y * 0.281 * M + X * 0.063 * M * s,
            ],
            0.074 * M,
            0.97,
            9,
        )


def roof():
    for side in [0, 1]:
        for s in [-1, 1]:
            covers(side, s)
    ridges()
