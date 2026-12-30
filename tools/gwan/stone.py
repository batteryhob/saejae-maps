"""Stone courses measured from the unpainted gate (+Z approach, Y up).

The arch, vault and adjoining ashlar share spring points and division angles.
All bedding and bevels are geometry. The only material is the pavilion granite.
"""

from common import X, Y, Z, beam, np, rnd, stone, vec, face, lerp, math, unit, pi

DECK = (0.867712 - 0.103) * 18
SPRING, RADIUS, RISE = 4.38, 6.17, 5.80
RING, N = 1.69, 19
CAP = 12.34
# A 6.1 m leaf pivots at z=6.85 towards -Z. Leave space for the
# ironwork at both ends and the dressed stone projecting below the soffit.
RECESS_BACK, RECESS_FRONT, SOFFIT = 0.32, 7.26, 10.41
M = "Granite"


def width(y):
    return 15.62 - 0.037 * y


def depth(y):
    return 8.29 - 0.017 * y


def arc(i, extra=0):
    a = i * pi / N
    return vec((RADIUS + extra) * math.cos(a), SPRING + (RISE + extra) * math.sin(a), 0)


def panel(name, points, outward, tone):
    p = np.asarray(points)
    if np.dot(np.cross(p[1] - p[0], p[-1] - p[0]), outward) < 0:
        p = np.roll(p[::-1], 1, axis=0)
    face(name, M, p, tone, axis=1, meter=1.16)


def dressed(name, points, axis, tone, bevel=0.062):
    """Slightly varied hand-dressed perimeter, chamfer, and recessed joint."""
    p = np.asarray(points)
    if np.dot(np.cross(p[1] - p[0], p[-1] - p[0]), axis) < 0:
        p = np.roll(p[::-1], 1, axis=0)
    onward = unit(np.roll(p, -1, 0) - p)
    inward = np.cross(axis, onward)
    directions = inward + np.roll(inward, 1, 0)
    directions /= np.maximum(0.11, (inward * directions).sum(1))[:, None]
    # The casing rests on the original course; only the outer arris varies.
    widths = np.array([rnd(0.64, 1.27) * bevel for _ in p])
    lip = p + 0.009 * directions
    top = lip + directions * widths[:, None] + axis * bevel * 0.72
    for i, n in enumerate(inward):
        j = (i + 1) % len(p)
        highlight = 0.82 + 0.225 * (-n[1])
        face(name, M, [lip[i], lip[j], top[j], top[i]], tone * highlight, meter=1.15)
    face(name, M, top, tone, axis=1, meter=1.18)


def arch_and_vault():
    # Keep both mouths and the full-height jambs. Above the spring line the
    # barrel stops short of the front reveal so the arched leaves can swing.
    jambs = [0, 1.63, 3.18, SPRING]
    opening = [vec(RADIUS, y, 0) for y in jambs[:-1]]
    opening += [arc(i) for i in range(N + 1)]
    opening += [vec(-RADIUS, y, 0) for y in jambs[-2::-1]]
    casing = [vec(RADIUS + RING, y, 0) for y in jambs[:-1]]
    casing += [arc(i, RING) for i in range(N + 1)]
    casing += [vec(-RADIUS - RING, y, 0) for y in jambs[-2::-1]]
    for i, (a, b) in enumerate(zip(opening, opening[1:])):
        c, d = casing[i], casing[i + 1]
        normal = unit(np.cross(Z, b - a))
        keystone = i == len(opening) // 2 - 1
        # The voussoirs project beyond the face. Both mouths are finished.
        for s in (-1, 1):
            axis = Z * s
            relief = 0.155 if keystone else rnd(0.086, 0.126)
            mouth = [q + axis * (depth(q[1]) + relief) for q in (a, c, d, b)]
            foot = [q + axis * (depth(q[1]) - 0.032) for q in (a, c, d, b)]
            for j in range(4):
                k = (j + 1) % 4
                out = np.cross(mouth[k] - mouth[j], Z)
                panel("Arch", [foot[j], foot[k], mouth[k], mouth[j]], out, 0.69)
            panel("Arch", mouth, axis, 0.44)
            dressed("Arch", mouth, axis, 0.995 if keystone else rnd(0.84, 0.971), 0.076)
        # Recessed faces cut to the same angles as the outer ring.
        z1 = depth(a[1]) - 0.032
        z2 = depth(b[1]) - 0.032
        overhead = min(a[1], b[1]) >= SPRING
        end_a, end_b = (RECESS_BACK, RECESS_BACK) if overhead else (z1, z2)
        p = [a - Z * z1, b - Z * z2, b + Z * end_b, a + Z * end_a]
        panel("Vault", p, normal, 0.38)
        div = (
            [-1.0, -0.76, -0.412, -0.08, 0.27, 0.68, 1.0]
            if i % 2
            else [-1.0, -0.61, -0.22, 0.16, 0.51, 0.81, 1.0]
        )
        # Keep six dressed blocks per course so the original seeded bevels
        # and pigment offsets on the rest of the tower remain identical.
        def intervals(z):
            if overhead:
                # Five blocks behind the recess and one in the front reveal.
                cuts = [lerp(-z, RECESS_BACK, (t + 1) / (div[-2] + 1)) for t in div[:-1]]
                return [*zip(cuts, cuts[1:]), (RECESS_FRONT, z)]
            return [(z * u, z * v) for u, v in zip(div, div[1:])]

        for (start, end), (u, v), (w, t) in zip(zip(div, div[1:]), intervals(z1), intervals(z2)):
            patch = [a + Z * u, b + Z * w, b + Z * t, a + Z * v]
            value = rnd(0.51, 0.65) + 0.226 * abs((start + end) * 0.5)
            dressed("Vault", patch, normal, value, 0.054)
    return jambs


def swing_recess():
    # Front reveal bedding and the two shoulders between the arch and the
    # square chamber. Vertical cuts meet the original radial joints exactly.
    for i in range(N):
        a, b = arc(i), arc(i + 1)
        front = [a + Z * RECESS_FRONT, b + Z * RECESS_FRONT]
        front += [q + Z * (depth(q[1]) - 0.032) for q in (b, a)]
        panel("Vault", front, np.cross(Z, b - a), 0.38)
        for z, normal in [(RECESS_BACK, Z), (RECESS_FRONT, -Z)]:
            p = [a, b, vec(b[0], SOFFIT, 0), vec(a[0], SOFFIT, 0)]
            panel("Vault", [q + Z * z for q in p], normal, rnd(0.47, 0.57))

    def courses(origin, span, inward, rows):
        def corner(row, z):
            return origin + span * (row / rows) + z * Z

        for row in range(rows):
            cuts = joints(RECESS_BACK, RECESS_FRONT, 3, row)
            for lo, hi in zip(cuts, cuts[1:]):
                p = [
                    corner(row, lo),
                    corner(row + 1, lo),
                    corner(row + 1, hi),
                    corner(row, hi),
                ]
                panel("Vault", p, inward, 0.38)
                dressed("Vault", p, inward, rnd(0.49, 0.65), 0.054)

    for s in (-1, 1):
        courses(vec(s * RADIUS, SPRING, 0), Y * (SOFFIT - SPRING), -s * X, 4)
    courses(vec(-RADIUS, SOFFIT, 0), X * (2 * RADIUS), -Y, 6)


def joints(lo, hi, count, row):
    stagger = 0.136 * (-1) ** row
    return (
        [lo]
        + [lerp(lo, hi, (i + stagger + rnd(-0.16, 0.16)) / count) for i in range(1, count)]
        + [hi]
    )


def wall(jambs):
    # Fit the courses to the outer ends of the wedge stones. A wider course
    # next to the keystone spans the last three radial joints.
    ends = [vec(RADIUS + RING, y, 0) for y in jambs[:-1]]
    ends += [arc(i, RING) for i in range(N // 2 + 1)]
    levels = ends[:-3] + [ends[-1]]
    for row, (a, b) in enumerate(zip(levels, levels[1:])):
        y0, y1 = a[1], b[1]
        x0, x1 = width(y0), width(y1)
        z0, z1 = depth(y0), depth(y1)
        for s in (-1, 1):
            for side in (-1, 1):

                def locate(x, y):
                    return vec(s * x, y, side * depth(y))

                count = max(2, round((x0 - a[0]) / 3.06) + row % 2)
                cuts = joints(a[0], x0, count, row)
                for j, (u, v) in enumerate(zip(cuts, cuts[1:])):
                    right = x1 if j == count - 1 else v
                    left = u if j else b[0]
                    profile = [(v, y0), (right, y1), (left, y1)]
                    if not j and row == len(levels) - 2:
                        profile += [(q[0], q[1]) for q in ends[-2:-4:-1]]
                    profile += [(u, y0)]
                    # The outside top corner can see the full concave edge.
                    profile = profile[1:] + profile[:1]
                    p = [locate(*pair) for pair in profile]
                    panel("Wall", p, side * Z, 0.45)
                    dressed("Wall", p, side * Z, rnd(0.758, 0.93), rnd(0.049, 0.084))
            cuts = joints(-z0, z0, 5 + row % 2, row)
            for u, v in zip(cuts, cuts[1:]):
                p = [
                    vec(s * x0, y0, u),
                    vec(s * x0, y0, v),
                    vec(s * x1, y1, v * z1 / z0),
                    vec(s * x1, y1, u * z1 / z0),
                ]
                panel("Wall", p, s * X, 0.45)
                dressed("Wall", p, s * X, rnd(0.74, 0.916))
    # Close both feet, even when viewed up from below the pass.
    for side in (-1, 1):
        for lo, hi, z in [
            (RADIUS, RADIUS + RING, depth(0) + 0.125),
            (RADIUS + RING, width(0), depth(0)),
        ]:
            panel(
                "Wall",
                [vec(side * x, 0, b) for x, b in [(lo, -z), (hi, -z), (hi, z), (lo, z)]],
                -Y,
                0.56,
            )
    crown = ends[-1][1]
    beam("Wall", M, (0, 0.5 * (CAP + crown), 0), (30.39, CAP - crown + 0.012, 16.245), 0.68)
    row = np.linspace(-15.195, 15.195, 10)
    for s in (-1, 1):
        for u, v in zip(row, row[1:]):
            p = [vec(x, y, 8.1225 * s) for x, y in [(u, crown), (v, crown), (v, CAP), (u, CAP)]]
            dressed("Wall", p, s * Z, rnd(0.835, 0.956), 0.048)


def parapet():
    # The central stone bed is level. The crown and parapets leave a channel
    # around the timber sill, as measured on the source tower.
    beam("Parapet", M, (0, (CAP + DECK) / 2.0, 0), (26.52, DECK - CAP, 10.90), 0.73)
    for s in (-1, 1):
        for side in (False, True):
            end = 6.61 if side else 14.84
            n = 5 if side else 11

            def slab(a, b, base, h, w):
                t = (a + b) * 0.5
                d = 14.19 if side else 7.24
                x, z = (s * d, t) if side else (t, s * d)
                step = (w, b - a) if side else (b - a, w)
                stone("Parapet", x, z, base, step[0], step[1], h)

            for j in range(n):
                u = lerp(-end, end, j / n)
                v = lerp(-end, end, (j + 1) / n)
                slab(
                    u + (0.32 if j else 0), v - (0.32 if j < n - 1 else 0), CAP - 0.006, 0.90, 1.10
                )
                slab(u + 0.012, v - 0.012, CAP + 0.881, 0.595, 1.28)


def stonework():
    jambs = arch_and_vault()
    wall(jambs)
    parapet()
    swing_recess()
