"""Metres, Y-up. Lod-independent seed streams retain silhouettes on tile changes.

The shared blade shader reads the component from the integer UV.y band and
the normalized axial coordinate from its fractional part. All surfaces use
the same shader, so no change to the project's draw or scatter logic is needed.
"""

import math
import struct
import sys
from itertools import pairwise
from math import cos, pi, sin, tau
from pathlib import Path
from random import Random

import numpy as np

Y = np.array([0.0, 1.0, 0.0])
X = np.array([1.0, 0.0, 0.0])
Z = np.array([0.0, 0.0, 1.0])
GOLD = pi * (3 - math.sqrt(5))
(
    GRASS,
    STRAP,
    CULM,
    PLUME,
    STEM,
    WHITE,
    YELLOW,
    PINK,
    DISK,
    FERN,
    BARK,
    AZ_LEAF,
    AZ_FLOWER,
    AZ_STAMEN,
    TUBE,
) = range(15)

# All curve functions below are sampled synchronously. None are retained.


def radial(a):
    return cos(a) * X + sin(a) * Z


def unit(p):
    return p / max(np.linalg.norm(p), 1.0e-8)


def hue(role, x):
    t = min(1.0, max(0.0, x))
    # Preserve a usable palette under the existing alternate looks.
    if role in (GRASS, STEM, FERN, AZ_LEAF):
        return (0.078 + 0.57 * t, 0.14 + 0.72 * t, 0.094 + 0.24 * t)
    if role in (STRAP, CULM, PLUME, BARK):
        return (0.28 + 0.69 * t, 0.18 + 0.69 * t, 0.055 + 0.45 * t)
    if role in (PINK, AZ_FLOWER):
        return (0.83 + 0.17 * t, 0.12 + 0.54 * t, 0.36 + 0.45 * t)
    if role in (YELLOW, DISK, AZ_STAMEN, TUBE):
        return (0.96 + 0.04 * t, 0.56 + 0.42 * t, 0.04 + 0.21 * t)
    return (0.928 + 0.072 * t, 0.807 + 0.193 * t, 0.845 + 0.155 * t)


class Mesh:
    def __init__(self, lod, variant):
        self.v = []
        self.f = []
        self.lod = lod
        self.variant = variant
        self.seed = [29531, 83087, 79939][variant]

    def rng(self, n):
        return Random(self.seed * 7417 + n * 54973)

    def vertex(self, p, n, role, u, t, h, s=1.0):
        i = len(self.v)
        self.v.append((*p, *unit(n), u, role + 0.065 + 0.87 * t, *hue(role, h), s))
        return i

    def quad(self, i, j, k, l):
        self.f.extend((i, j, k, i, k, l))

    def ribbon(self, role, spine, side, normal, tone, cuts, rachis=lambda t: 1.0):
        """One indexed tapered strip. The last point is always a free brush tip."""
        first = len(self.v)
        for t in cuts[:-1]:
            p = spine(t)
            v = side(t)
            n = normal(t)
            c = tone(t)
            q = unit(v)
            k = self.vertex(p - v, n - q * 0.21, role, 0.0, t, c - 0.044, rachis(t))
            self.vertex(p + v, n + q * 0.21, role, 1.0, t, c + 0.044, rachis(t))
            if k > first:
                self.quad(k - 2, k - 1, k + 1, k)
        k = self.vertex(spine(1.0), normal(1.0), role, 0.5, 1.0, tone(1.0), rachis(1.0))
        self.f.extend((k - 2, k - 1, k))

    def cane(self, role, spine, a, w, brightness, cuts, planes=2):
        """An upright stem with a non-degenerate top ring at the flower."""
        for j in range(planes):
            side = radial(a + j * pi / 2.0)
            n = radial(a + pi / 2.0 + j * pi / 2.0) + Y * 0.44
            first = len(self.v)
            for t in cuts:
                p = spine(t)
                v = side * w * (0.55 - 0.22 * t)
                k = self.vertex(p - v, n, role, 0.0, t, brightness + 0.29 * t)
                self.vertex(p + v, n, role, 1.0, t, brightness + 0.29 * t + 0.103)
                if k > first:
                    self.quad(k - 2, k - 1, k + 1, k)

    def save(self, path):
        v = np.asarray(self.v, dtype="<f4")
        f = np.asarray(self.f, dtype="<u4")
        assert v.shape[1] == 12 and len(f) % 3 == 0 and np.isfinite(v).all()
        assert 0 <= f.min() and f.max() < len(v)
        assert np.min(np.linalg.norm(v[:, 3:6], axis=1)) > 0.998
        p = v[f.reshape(-1, 3), :3]
        assert (
            np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1).min() > 1.0e-9
        ), path
        with path.open("wb") as out:
            out.write(struct.pack("<I", len(v)))
            out.write(v.tobytes())
            out.write(struct.pack("<I", len(f)))
            out.write(f.tobytes())
        print(path.name, len(v), len(f) // 3, "height", round(float(v[:, 1].max()), 3))


def blade(m, r, role, foot, angle, span, width, lift, sweep, tilt, pressure, lean=0.0, detail=None):
    """Quadratic centreline, rolled tip and eccentric waist. Side planes meet along
    the long axis in pigment, while the actual silhouette stays one tapered strip."""
    head = radial(angle)
    side = radial(angle + pi / 2.0)
    drift = r.uniform(-0.24, 0.24)
    twist = r.uniform(-0.91, 0.91)
    roll = r.uniform(-0.43, 0.43)
    normal = unit(Y + head * 0.74 + side * r.uniform(-0.3, 0.3))

    def path(t):
        return foot + span * (
            Y * t * (lift + (1.0 - t) * tilt)
            + head * t * (lean + sweep * t)
            + side * (drift * t * t)
        )

    def edge(t):
        a = roll + t * twist
        across = side * cos(a) + (head * cos(t * tilt) - Y * sin(t * tilt)) * sin(a)
        shape = (0.57 + 0.61 * sin(t * pi)) * (1.0 - t**1.79)
        return across * shape * width * 0.5

    def tone(t):
        return 0.12 + 0.54 * t + 0.21 * sin(t * 2.7) + pressure

    n = m.lod if detail is None else detail
    m.ribbon(
        role,
        path,
        edge,
        lambda t: normal,
        tone,
        [(0, 0.27, 0.54, 0.79, 1.0), (0, 0.413, 1.0), (0, 0.44, 1.0)][n],
    )


def meadow(m, scale=1.0, tiny=False):
    """Coarser clustered strokes and a few thin high notes, all three-dimensional."""
    phase = m.rng(0).random() * tau
    count = [25, 18, 10][m.lod] if not tiny else [12, 8, 4][m.lod]
    shape = m.variant
    for i in range(count):
        r = m.rng(8 + i)
        # Three staggered bud bases, slightly fanned outward.
        group = (i * 2) % 3
        a = phase + GOLD * i + r.uniform(-0.36, 0.36)
        d = ((i * 7 + 1) % 19) / 19.0
        axis = radial(a)
        pad = radial(phase + group * tau / 3)
        foot = (axis * d * 0.072 + pad * [0.079, 0.103, 0.119][shape]) * scale - Y * 0.049
        span = r.uniform(0.43, 0.71) * scale * (1.0 - 0.353 * d**1.46) * [1.12, 0.88, 1.04][shape]
        width = (
            r.uniform(0.039, 0.093) * scale * [1.0, 1.24, 1.51][m.lod] * [0.91, 1.19, 1.032][shape]
        )
        sweep = (0.132 + d**1.53 * 0.812) * r.uniform(0.72, 1.14) * [0.79, 1.13, 1.04][shape]
        lift = 1.0 - d**1.41 * r.uniform(0.54, 1.02) * [1.0, 0.92, 0.98][shape]
        pressure = r.uniform(-0.25, 0.18) - 0.15 * d
        if i % 7 == 3:
            width *= 0.55
            span *= 1.16
        blade(
            m,
            r,
            GRASS,
            foot,
            a,
            span,
            width,
            lift,
            sweep,
            0.21 + d * 0.51,
            pressure,
            0.063 + 0.12 * d,
        )


def silver(m):
    """Alternating basal blades and separate flowering canes. A glossy,
    arching rachis joins each flowering head to 3D, splayed racemes."""
    phase = m.rng(0).random() * tau
    size = [1.0, 0.89, 1.06][m.variant]
    count = [7, 6, 8][m.variant] - (2 if m.lod == 2 else 0)
    for i in range(count):
        r = m.rng(71 + i)
        a = phase + i * GOLD
        d = ((i * 5) % 8) / 8.0
        foot = radial(a) * (0.023 + 0.11 * d) - Y * 0.051
        h = r.uniform(0.999, 1.32) * size - 0.169 * d
        outward = radial(a) * (0.046 + 0.227 * d) + radial(phase) * r.uniform(0.033, 0.12)

        def cane(t, foot=foot, h=h, outward=outward):
            return foot + t * Y * h + outward * t * (0.4 + 0.6 * t)

        col = r.uniform(0.12, 0.52)
        m.cane(
            CULM,
            cane,
            a,
            [0.014, 0.018, 0.026][m.lod],
            col,
            [0.0, 0.39, 0.72, 1.0] if m.lod == 0 else [0.0, 1.0],
            2 if m.lod == 0 else 1,
        )
        p = cane(1.0)
        angle = phase + r.uniform(-1.02, 1.02)
        along = radial(angle)
        left = radial(angle + pi / 2)
        length = r.uniform(0.492, 0.62) * size
        fall = r.uniform(0.533, 0.792)
        lengthwise = along * 0.171 + outward * 0.357

        def arc(t, along=along, fall=fall, length=length, lengthwise=lengthwise, p=p):
            return p + length * t * (Y * (1.194 - fall * t) + lengthwise + along * 0.174 * t)

        normal = unit(Y + left * 0.56)
        bias = r.uniform(-0.13, 0.14) + 0.058 * (1.0 - d)
        m.ribbon(
            PLUME,
            arc,
            lambda t, left=left: (
                left * (0.009 + 0.009 * sin(t * pi)) * (1.71 if m.lod == 2 else 1.0)
            ),
            lambda t, normal=normal: normal,
            lambda t, bias=bias: 0.41 + 0.4 * t + bias,
            (0.0, 0.42, 0.77, 1.0) if m.lod == 2 else (0, 0.23, 0.49, 0.78, 1.0),
            lambda t: t,
        )
        n = (14, 9, 4)[m.lod]
        for j in range(n):
            g = m.rng(2773 + i * 37 + j)
            t = (j + 0.21) / n * 0.699
            u = min(1.0, t + g.uniform(0.274, 0.415))
            rot = j * GOLD + i
            tangent = unit(arc(t + 0.01) - arc(t))
            e = unit(np.cross(left, tangent))
            sidevec = left * cos(rot) + e * sin(rot)
            across = unit(np.cross(sidevec, tangent))
            offset = g.uniform(0.041, 0.094) * (1.0 - 0.57 * t)

            def path(v, offset=offset, sidevec=sidevec, t=t, u=u):
                return arc(t + (u - t) * v) + sidevec * (offset * (1.0 - (1.0 - v) ** 1.56))

            amp = g.uniform(0.0085, 0.0153) * [1.0, 1.47, 2.38][m.lod]

            def side(v, across=across, amp=amp, sidevec=sidevec):
                return amp * (0.68 + 0.46 * sin(pi * v)) * (across + sidevec * (0.58 - 0.7 * v))

            hueval = bias + g.uniform(-0.171, 0.189)
            m.ribbon(
                PLUME,
                path,
                side,
                lambda v, sidevec=sidevec: unit(Y + sidevec * 0.57),
                lambda v, hueval=hueval, t=t: 0.32 + hueval + v * 0.47 + t * 0.56,
                [(0.0, 0.38, 0.67, 1.0), (0.0, 0.51, 1.0), (0.0, 0.48, 1.0)][m.lod],
                lambda v, t=t, u=u: t + (u - t) * v,
            )
        if m.lod == 0:
            # Two fine, dry last strokes create the feathered fringe.
            for j in range(2):
                z = m.rng(9341 + i * 3 + j)
                t = z.uniform(0.003, 0.073)
                amount = min(1.0 - t, z.uniform(0.61, 0.96))
                off = left * (-1 if j == 0 else 1) * z.uniform(0.055, 0.105) + Y * z.uniform(
                    0.016, 0.09
                )
                m.ribbon(
                    PLUME,
                    lambda v, amount=amount, off=off, t=t: arc(t + amount * v) + off * v,
                    lambda v, left=left: (left + Y * 0.24) * (0.007 - 0.003 * v),
                    lambda v, normal=normal: normal,
                    lambda v, bias=bias: 0.41 + v * 0.52 + bias,
                    (0.0, 0.28, 0.519, 0.76, 1.0),
                    lambda v, amount=amount, t=t: t + amount * v,
                )
        for j in range((2, 1, 0)[m.lod]):
            r = m.rng(912 + i * 7 + j)
            b = a + j * pi + r.uniform(-0.74, 0.56)
            blade(
                m,
                r,
                STRAP,
                cane(0.31 + 0.25 * j),
                b,
                r.uniform(0.36, 0.57),
                0.048,
                0.147,
                0.74,
                1.09,
                col - 0.3,
                0.2,
                detail=1 if m.lod else 0,
            )
    for i in range((33, 25, 9)[m.lod]):
        r = m.rng(331 + i)
        a = phase + GOLD * i + r.uniform(-0.23, 0.23)
        d = ((i * 11) % 27) / 27.0 + r.uniform(0.0, 0.32)
        d = d if i % 4 else 0.844
        foot = radial(a) * (0.033 + 0.097 * d) - Y * 0.058
        span = r.uniform(0.81, 1.22) * size - d * 0.25
        width = r.uniform(0.031, 0.067) * [1.0, 1.31, 1.88][m.lod]
        blade(
            m,
            r,
            STRAP,
            foot,
            a,
            span,
            width,
            0.93 - d * 0.98,
            0.113 + d * 0.75,
            0.29 + d * 0.96,
            r.uniform(-0.28, 0.19),
            0.04 + 0.095 * d,
        )


def tangent_frame(axis):
    """Two perpendicular tangent directions. Keep a distinct upper flower lobe."""
    axis = unit(axis)
    axis_hint = Y if abs(axis[1]) < 0.97 else Z
    front = unit(axis_hint - axis * axis.dot(axis_hint))
    return front, np.cross(axis, front)


def spoke(front, left, a):
    return cos(a) * front + sin(a) * left


def field_blossom(m, r, role, root, axis, radius):
    """Thin ray florets for white/pink daisies, round, notched yellow petals."""
    front, left = tangent_frame(axis)
    raycount = 5 if role == YELLOW else [8, 7, 6][m.lod]
    phase = r.random() * tau
    bias = r.uniform(-0.135, 0.135)
    disk_radius = radius * (0.227 if role == YELLOW else 0.256)
    if m.lod == 2:
        # A distant flower is still a cup, not a camera-facing card.
        k = m.vertex(root, axis, role, 0.5, 0.13, 0.31 + bias)
        for i in range(raycount):
            u = spoke(front, left, phase + i * tau / raycount)
            p = root + radius * (u * r.uniform(0.93, 1.09) + axis * 0.18)
            m.vertex(p, axis - u * 0.32, role, i % 2, r.uniform(0.79, 0.99), 0.94 + bias)
        for i in range(raycount):
            m.f.extend((k, k + 1 + i, k + 1 + (i + 1) % raycount))
        return
    # A shallow centre dome meets the supporting stem exactly.
    h = m.vertex(root, axis, DISK, 0.5, 0.23, 0.7)
    for i in range(raycount):
        u = spoke(front, left, phase + (i - 0.5) * tau / raycount)
        p = root + disk_radius * (u + axis * 0.35)
        m.vertex(p, axis, DISK, i % 2, 0.87, 0.96)
    for i in range(raycount):
        m.f.extend((h, h + 1 + i, h + 1 + (i + 1) % raycount))
    for i in range(raycount):
        a = phase + i * tau / raycount
        u = spoke(front, left, a)
        v = spoke(front, left, a + pi / 2)
        n = unit(axis - u * 0.32 + Y * 0.23)
        length = radius * r.uniform(0.86, 1.09)
        width = radius * (0.573 if role == YELLOW else 0.337) * r.uniform(0.89, 1.14)
        lift = axis * radius * r.uniform(0.18, 0.37)
        shoulder = length * 0.58 * u + 0.39 * lift
        tip = length * u + lift
        k = m.vertex(root, n, role, 0.5, 0.0, 0.21 + bias)
        if m.lod == 0:
            m.vertex(root + shoulder - v * width, n, role, 0.06, 0.567, 0.59 + bias)
            m.vertex(root + shoulder + v * width, n, role, 0.94, 0.567, 0.68 + bias)
            m.vertex(root + tip * 0.903 - v * width * 0.668, n, role, 0.19, 0.89, 0.82 + bias)
            m.vertex(root + tip * 0.903 + v * width * 0.672, n, role, 0.81, 0.89, 0.78 + bias)
            if role == YELLOW:
                # The tip folds back into the petal, forming a notch.
                m.vertex(root + tip * 0.847, n, role, 0.52, 0.78, 0.96)
                m.f.extend(
                    (k, k + 1, k + 2, k + 1, k + 3, k + 5, k + 1, k + 5, k + 2, k + 2, k + 5, k + 4)
                )
            else:
                m.vertex(root + tip, n, role, 0.51, 1.0, 0.98 + bias)
                m.f.extend(
                    (k, k + 1, k + 2, k + 1, k + 3, k + 4, k + 1, k + 4, k + 2, k + 3, k + 5, k + 4)
                )
        else:
            m.vertex(root + tip * 0.87 - v * width * 0.91, n, role, 0.08, 0.91, 0.74 + bias)
            m.vertex(root + tip * 0.87 + v * width * 0.91, n, role, 0.94, 0.95, 0.89 + bias)
            m.f.extend((k, k + 1, k + 2))


def flowers(m):
    """White and pink heads rise singly above slim alternating stem leaves."""
    meadow(m, 0.51, True)
    phase = m.rng(71).random() * tau
    count = [9, 7, 8][m.variant] - (1 if m.lod == 2 else 0)
    for i in range(count):
        r = m.rng(157 + i)
        angle = phase + GOLD * i
        v = radial(angle)
        d = ((i * 3) % 8 + 0.5) / 8
        foot = v * (0.039 + 0.073 * d) - Y * 0.04
        h = r.uniform(0.47, 0.729) - 0.124 * d
        lean = v * r.uniform(0.09, 0.207) + radial(phase) * 0.063

        def stem(t, foot=foot, h=h, lean=lean):
            q = t if m.lod == 2 else min(1.195 * t, 0.811 * t + 0.19)
            return foot + t * Y * h + lean * q

        cuts = [0.0, 1.0] if m.lod == 2 else [0.0, 0.495, 1.0]
        m.cane(STEM, stem, angle, [0.009, 0.013, 0.019][m.lod], 0.14, cuts, 2 if m.lod == 0 else 1)
        n = unit(Y + v * r.uniform(0.27, 1.46) + radial(phase) * r.uniform(-0.43, 0.34))
        role = WHITE if i % 4 != m.variant else PINK
        radius = r.uniform(0.029, 0.053) * [1.0, 1.16, 1.25][m.lod]
        field_blossom(m, r, role, stem(1.0), n, radius)
        for j in range([5, 3, 1][m.lod]):
            g = m.rng(5104 + 11 * i + j)
            a = angle + j * pi + g.uniform(-0.36, 0.41)
            blade(
                m,
                g,
                STEM,
                stem(0.24 + 0.094 * j),
                a,
                g.uniform(0.15, 0.239) - 0.017 * j,
                0.031,
                0.46,
                0.56,
                0.67,
                0.015,
                0.29,
                detail=1,
            )


def yellow(m):
    """Cinquefoil motif. Low slanting stems, compound leaves, shallow flowers."""
    phase = m.rng(12).random() * tau
    for i in range([5, 6, 4][m.variant]):
        r = m.rng(1101 + i)
        a = phase + i * GOLD
        u = radial(a)
        foot = u * 0.027 - Y * 0.029
        length = r.uniform(0.333, 0.512)
        slope = r.uniform(0.452, 0.852)

        def stem(t, foot=foot, length=length, slope=slope, u=u):
            return foot + t * length * (
                Y * (slope + 0.21 * max(0.0, 1.0 - t)) + u * (1.093 - 0.687 * slope)
            )

        cut = [0.0, 0.728, 1.0] if m.lod == 0 else [0.0, 1.0]
        m.cane(STEM, stem, a, [0.012, 0.013, 0.021][m.lod], 0.154, cut, 2 if m.lod == 0 else 1)
        for j in range(1 if m.lod == 2 else 2):
            g = m.rng(9031 + i * 3 + j)
            if j:
                start = stem(0.728)
                angle = a + g.choice([-1.0, 1.0]) * g.uniform(1.0, 1.55)
                bud = start + Y * g.uniform(0.048, 0.107) + radial(angle) * g.uniform(0.052, 0.126)
                m.cane(
                    STEM,
                    lambda t, bud=bud, start=start: start + t * (bud - start),
                    angle,
                    0.012,
                    0.17,
                    [0.0, 1.0],
                    1,
                )
            else:
                bud = stem(1.0)
            axis = unit(Y + u * g.uniform(0.15, 0.93) + radial(phase) * g.uniform(-0.29, 0.34))
            rad = g.uniform(0.038, 0.054) * [1.0, 1.22, 1.47][m.lod]
            field_blossom(m, g, YELLOW, bud, axis, rad)
    # Opposite paired leaflets and a single terminal leaflet on each arch.
    for i in range([9, 7, 5][m.lod]):
        r = m.rng(284 + i)
        a = phase + i * GOLD + r.uniform(-0.31, 0.31)
        u = radial(a)
        left = radial(a + pi / 2)
        start = u * 0.038 - Y * 0.032
        h = r.uniform(0.13, 0.21)
        reach = r.uniform(0.135, 0.273)

        def path(t, h=h, reach=reach, start=start, u=u):
            return start + t * (Y * (h + 0.193 * (1.0 - t)) + u * reach)

        if m.lod == 2:
            m.ribbon(
                STEM,
                path,
                lambda t, left=left: left * (0.011 + 0.093 * sin(pi * t)),
                lambda t, u=u: Y + u * 0.44,
                lambda t: 0.11 + 0.58 * t,
                (0.0, 0.559, 1.0),
            )
            continue
        counter = [3, 2][m.lod]
        cuts = [0.0] + [0.459 + 0.376 * j / (counter - 1) for j in range(counter)] + [1.0]
        m.cane(STEM, path, a + pi / 2, 0.014, 0.19, cuts, 1)
        for j in range(counter * 2 + 1):
            t = cuts[1 + j // 2] if j < counter * 2 else 1.0
            broad = 0.69 + 0.39 * t
            foot = path(t)
            v = unit(u * 0.39 + left * (-1 if j % 2 else 1)) if t < 1.0 else u
            n = unit(Y + 0.33 * v)
            width = r.uniform(0.027, 0.047) * broad * [1.0, 1.22][m.lod]
            extension = v * r.uniform(0.073, 0.124) * broad + Y * r.uniform(-0.019, 0.025)
            side = unit(np.cross(v, n))
            tone = r.uniform(-0.101, 0.083)
            m.ribbon(
                STEM,
                lambda s, extension=extension, foot=foot: (
                    foot + extension * s + 0.064 * Y * s * (1.0 - s)
                ),
                lambda s, side=side, width=width: (
                    side * width * (0.125 + 0.82 * sin(pi * s * 0.826))
                ),
                lambda s, n=n: n,
                lambda s, tone=tone: 0.17 + 0.41 * s + tone,
                (0.0, 0.45, 0.76, 1.0) if m.lod == 0 else (0.0, 0.639, 1.0),
            )


def fern(m):
    phase = m.rng(31).random() * tau
    count = [9, 6, 5][m.lod]
    for i in range(count):
        r = m.rng(351 + i)
        a = phase + GOLD * i + r.uniform(-0.16, 0.16)
        u = radial(a)
        across = radial(a + pi / 2)
        d = ((i * 7) % 11) / 10.0
        length = r.uniform(0.59, 0.83) * [1.07, 0.88, 1.0][m.variant]
        base = u * 0.041 - Y * 0.027
        reach = 0.29 + 0.58 * d
        rise = 0.994 - 0.75 * d
        curl = 0.34 + 0.72 * d
        swerve = r.uniform(-0.24, 0.19)
        twist = r.uniform(-0.37, 0.37)

        def path(
            t,
            across=across,
            base=base,
            curl=curl,
            length=length,
            reach=reach,
            rise=rise,
            swerve=swerve,
            u=u,
        ):
            return base + t * length * (
                u * reach * (0.52 + 0.48 * t) + Y * (rise + (1.0 - t) * curl) + across * swerve * t
            )

        brightness = r.uniform(-0.21, 0.04) + 0.092 * (1.0 - d)
        if m.lod == 2:

            def edge(t, across=across, length=length):
                return across * length * (0.019 + 0.15 * sin(pi * t)) * (0.48 + 0.38 * t)

            m.ribbon(
                FERN,
                path,
                edge,
                lambda t, u=u: Y + u * 0.44,
                lambda t, brightness=brightness: 0.12 + 0.57 * t + brightness,
                (0.0, 0.44, 0.75, 1.0),
            )
            continue

        def rot(t, across=across, twist=twist):
            return unit(across + Y * (twist + 0.34 * t))

        # A continuous rib arches above the ground. Paired narrowing
        # pinnae are rooted directly on the same centreline.
        n = 8 if m.lod == 0 else 4
        knots = [0.0, 0.18] + [0.18 + 0.82 * (j + 1) / n for j in range(n)]
        m.ribbon(
            FERN,
            path,
            lambda t: rot(t) * (0.009 - 0.004 * t),
            lambda t, u=u: Y + u * 0.46,
            lambda t, brightness=brightness: 0.35 + 0.51 * t + brightness,
            knots,
        )
        for j in range(n):
            t = 0.18 + 0.82 * j / n
            tangent = unit(path(t + 0.01) - path(t))
            for sign in (-1, 1):
                g = m.rng(2271 + i * 31 + j * 2 + (sign + 1) // 2)
                root = path(t)
                out = rot(t) * sign
                amt = g.uniform(0.887, 1.087)
                size = length * (1.0 - t) ** 0.82 * (0.087 + 0.221 * sin(t * pi)) * amt
                end = root + size * (
                    out * (0.85 - 0.24 * t)
                    + tangent * (0.28 + 0.58 * t)
                    + Y * g.uniform(-0.14, 0.08)
                )
                width = (
                    length
                    * (0.022 + 0.016 * (1.0 - t))
                    * [1.19, 1.88][m.lod]
                    * min(1.0, (1.0 - t) * 4)
                )
                center = (root + end) * 0.5 + Y * (0.013 * (1.0 - t))
                normal = unit(Y + 0.54 * u + 0.36 * out)
                tone = brightness + g.uniform(-0.11, 0.124) + 0.43 * t
                k = m.vertex(root - tangent * width * 0.58, normal, FERN, 0.0, 0.0, 0.22 + tone)
                m.vertex(root + tangent * width * 0.61, normal, FERN, 1.0, 0.0, 0.25 + tone)
                if m.lod == 0 and j < 6:
                    m.vertex(center - tangent * width * 0.86, normal, FERN, 0.0, 0.47, 0.35 + tone)
                    m.vertex(center + tangent * width * 0.82, normal, FERN, 1.0, 0.47, 0.54 + tone)
                    m.vertex(end, normal, FERN, 0.5, 1.0, 0.72 + tone)
                    m.quad(k, k + 1, k + 3, k + 2)
                    m.f.extend((k + 2, k + 3, k + 4))
                else:
                    m.vertex(end, normal, FERN, 0.5, 1.0, 0.69 + tone)
                    m.f.extend((k, k + 1, k + 2))


def bell(m, r, role, root, axis, size, detail):
    """Five lobes flare from one throat. A yellow tube keeps its long profile."""
    tube = role == TUBE
    front, left = tangent_frame(axis)
    offset = r.uniform(-0.13, 0.14)
    spin = r.uniform(-0.26, 0.26)
    depth = 1.61 if tube else 0.811
    radius = size * (0.68 if tube else 1.0)

    def point(a):
        return spoke(front, left, a)

    # The simplified levels keep their position and orientation in the cluster.
    if detail >= 2:
        steps = 5 if detail == 3 else 8
        k = m.vertex(root, axis, role, 0.5, 0.13, 0.29 + offset)
        for i in range(steps):
            a = spin + i * tau / steps
            u = point(a)
            p = root + size * depth * axis * 0.83 + u * radius * r.uniform(0.878, 1.04)
            n = unit(axis - 0.51 * u + 0.11 * Y)
            m.vertex(p, n, role, i % 2, r.uniform(0.79, 0.99), 0.94 + offset)
        for i in range(steps):
            m.f.extend((k, k + 1 + i, k + 1 + (i + 1) % steps))
        return
    k = m.vertex(root, axis, role, 0.5, 0.0, 0.21 + offset)
    throat = depth * size * (0.74 if tube else 0.53)
    if detail == 0:
        for i in range(5):
            a = spin + (i - 0.5) * tau / 5.0
            u = point(a)
            p = root + axis * throat + u * radius * 0.291
            m.vertex(p, axis - u * 0.53, role, i % 2, 0.36, 0.48 + offset)
    ring = []
    # Paired outer points make a broad lobe. Their unequal widths give each
    # edge a broken brush silhouette without alpha testing or screen noise.
    for i in range(15):
        fold = i % 3 == 0
        a = spin + (i - 1.5) * tau / 15.0
        u = point(a)
        length = radius * (0.694 if fold else 0.97) * (1.0 + 0.129 * cos(a)) * r.uniform(0.92, 1.09)
        lift = depth * size * (0.769 if fold else r.uniform(0.86, 1.07))
        pos = root + u * length + axis * lift
        n = axis - u * (0.72 if tube else 0.33) + 0.18 * Y
        tone = 0.59 if fold else r.uniform(0.88, 0.996)
        ring.append(m.vertex(pos, n, role, [0.02, 0.37, 0.79][i % 3], tone, tone + offset))
    for i in range(5):
        bottom, first, second = ring[i * 3 : i * 3 + 3]
        next_base = ring[(i * 3 + 3) % 15]
        if detail == 0:
            s = k + i + 1
            g = k + 1 + (i + 1) % 5
            m.f.extend(
                (k, s, g, s, bottom, first, s, first, second, s, second, g, g, second, next_base)
            )
        else:
            m.f.extend((k, bottom, first, k, first, second, k, second, next_base))
    if detail == 0:
        for i in range(2):
            direction = point(0.57 + 2.35 * i)
            end = root + size * (axis * (depth + 0.032 + 0.1 * i) + direction * 0.18)
            k = m.vertex(root, axis, AZ_STAMEN, 0.5, 0.1, 0.19)
            m.vertex(end + left * radius * 0.041, axis, AZ_STAMEN, 1.0, 1.0, 0.97)
            m.vertex(end - left * radius * 0.041, axis, AZ_STAMEN, 0.0, 1.0, 0.79)
            m.f.extend((k, k + 1, k + 2))


def azalea(m):
    """Open, many-stemmed shrubs. The middle variant draws on Weigela."""
    phase = m.rng(55).random() * tau
    tube = m.variant == 1
    count = [9, 8, 7][m.variant] - (2 if m.lod == 2 else 0)
    for i in range(count):
        r = m.rng(543 + i)
        a = phase + i * GOLD
        d = ((i * 5) % 9) / 9.0
        u = radial(a)
        foot = u * 0.067 - Y * 0.058
        waist = u * r.uniform(0.067, 0.186) + Y * r.uniform(0.207, 0.32)
        height = [0.866, 0.824, 1.05][m.variant] + r.uniform(-0.11, 0.135) - 0.319 * d
        end = u * (0.14 + 0.313 * d) + Y * height + radial(phase) * (0.069 + 0.130 * (1.0 - d))
        if tube:
            end += u * 0.073
        cuts = ([0.0, 0.33, 0.69, 0.81, 1.0], [0.0, 0.54, 1.0], [0.0, 1.0])[m.lod]

        def node(t, end=end, foot=foot, waist=waist):
            return (1.0 - t) ** 2 * foot + 2 * t * (1.0 - t) * waist + t * t * end

        def stalk(t, cuts=cuts, end=end):
            for x1, x2 in pairwise(cuts):
                if t <= x2:
                    return node(x1) + (node(x2) - node(x1)) * ((t - x1) / (x2 - x1))
            return end

        m.cane(BARK, stalk, a, [0.028, 0.03, 0.044][m.lod], 0.11, cuts, 2 if m.lod == 0 else 1)
        for j in range([9, 6, 3][m.lod]):
            g = m.rng(1031 + i * 11 + j)
            t = 0.23 + j * [0.069, 0.093, 0.173][m.lod]
            axis = a + g.uniform(-1.06, 1.11) + pi * (j % 2)
            if tube:
                v = radial(axis)
                side = radial(axis + pi / 2)
                rise = Y * g.uniform(0.026, 0.133)
                extend = v * g.uniform(0.15, 0.239)
                start = stalk(t)
                w = g.uniform(0.057, 0.093) * [1.0, 1.33, 1.66][m.lod]
                m.ribbon(
                    AZ_LEAF,
                    lambda z, extend=extend, rise=rise, start=start: (
                        start + z * (extend + rise + Y * 0.23 * (1.0 - z))
                    ),
                    lambda z, side=side, w=w: side * w * (0.113 + 0.86 * sin(z * 2.88)),
                    lambda z, v=v: Y + 0.61 * v,
                    lambda z: 0.18 + 0.44 * z,
                    (0.0, 0.572, 1.0),
                )
            else:
                blade(
                    m,
                    g,
                    AZ_LEAF,
                    stalk(t),
                    axis,
                    g.uniform(0.189, 0.331),
                    [0.091, 0.119, 0.168][m.lod],
                    g.uniform(0.17, 0.55),
                    0.55,
                    0.61,
                    g.uniform(-0.21, 0.046),
                    0.29,
                    detail=1,
                )
        for j in range([4, 3, 2][m.lod]):
            g = m.rng(8129 + i * 7 + j)
            start = stalk(([1.0, 0.84, 0.71, 0.67] if tube else [1.0, 0.81, 0.69, 0.73])[j])
            b = a + [0.0, -1.28, 1.19, 2.4][j]
            bud = start + radial(b) * (0.024 + 0.059 * min(j, 1)) + Y * 0.058
            m.cane(
                BARK,
                lambda t, bud=bud, start=start: start + (bud - start) * t,
                b,
                0.013,
                0.1,
                [0.0, 1.0],
                1,
            )
            near_count = ([2, 2, 2, 1] if tube else [3, 3, 2, 2])[j]
            count_here = [near_count, 2 if j == 0 else 1, 1][m.lod]
            for k in range(count_here):
                c = b + 2.4 * k + g.uniform(-0.24, 0.24)
                axis = unit(
                    radial(c) + Y * (g.uniform(-0.33, 0.79) if tube else g.uniform(0.41, 2.14))
                )
                size = g.uniform(0.081, 0.126) * [1.0, 1.367, 1.81][m.lod]
                detail = (0 if j == 0 or (tube and j == 1) else 1, 2 if j == 0 else 3, 3)[m.lod]
                bell(
                    m,
                    m.rng(9051 + i * 21 + j * 3 + k),
                    TUBE if tube else AZ_FLOWER,
                    bud,
                    axis,
                    size,
                    detail,
                )


JOBS = {
    "grass": meadow,
    "silver": silver,
    "flower": flowers,
    "yellow": yellow,
    "fern": fern,
    "azalea": azalea,
}
if __name__ == "__main__":
    for kind in sys.argv[2:] or JOBS:
        for lod in range(3):
            for i in range(3):
                mesh = Mesh(lod, i)
                JOBS[kind](mesh)
                mesh.save(Path(sys.argv[1]) / f"{kind}_{lod}_{i}.bin")
