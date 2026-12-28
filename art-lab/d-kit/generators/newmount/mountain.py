"""Five mountain-floor motifs as indexed 3D meshes in metres, Y up.

This is an offline asset builder. No image layers, cameras, terrain edits, map
scripts, or imported plant models are involved. A shared mesh material reads the
component number from floor(UV.y) and distance along a stroke from fract(UV.y).
"""

import hashlib
import json
import struct
import sys
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
from random import Random

import numpy as np

X = np.array([1.0, 0.0, 0.0])
Y = np.array([0.0, 1.0, 0.0])
Z = np.array([0.0, 0.0, 1.0])
ANGLE = pi * (3.0 - sqrt(5.0))

# Correspond to D's existing colour bands. Only VIOLET has an extra palette.
HERB, FERN, WOOD, LEAF, FILAMENT, GOLD, VIOLET, IVORY = 4, 9, 10, 11, 13, 14, 15, 16


def axis(theta):
    return cos(theta) * X + sin(theta) * Z


def unit(v):
    return v / max(np.linalg.norm(v), 1e-10)


def lerp(a, b, t):
    return a + t * (b - a)


def frame(n):
    n = unit(n)
    v = Y if abs(n[1]) < 0.95 else Z
    front = unit(v - v.dot(n) * n)
    return front, np.cross(n, front)


def fallback(role, light):
    """Vertex RGB for the other D art looks. Green also controls leaf value."""
    t = float(np.clip(light, 0.0, 1.0))
    if role == WOOD:
        return (0.219 + 0.463 * t, 0.148 + 0.398 * t, 0.114 + 0.276 * t)
    if role in (LEAF, FERN, HERB):
        return (0.062 + 0.59 * t, 0.079 + 0.912 * t, 0.094 + 0.282 * t)
    if role == GOLD:
        return (0.91 + 0.087 * t, 0.491 + 0.501 * t, 0.069 + 0.161 * t)
    if role == VIOLET:
        return (0.582 + 0.392 * t, 0.29 + 0.419 * t, 0.819 + 0.164 * t)
    if role == FILAMENT:
        return (0.976, 0.643 + 0.311 * t, 0.161 + 0.333 * t)
    return (0.869 + 0.131 * t, 0.789 + 0.21 * t, 0.815 + 0.185 * t)


class Geometry:
    def __init__(self, lod, variant):
        self.v = []
        self.f = []
        self.lod = lod
        self.var = variant
        self.seed = [130117, 230269, 701117][variant]
        self.count = {}

    def rng(self, n):
        return Random(self.seed + 61781 * n)

    def label(self, key, amount=1):
        self.count[key] = self.count.get(key, 0) + amount

    def vertex(self, point, normal, role, u, t, tone):
        idx = len(self.v)
        self.v.append(
            (*point, *unit(normal), u, role + 0.065 + 0.87 * t, *fallback(role, tone), 1.0)
        )
        return idx

    def tri(self, i, j, k):
        self.f.extend((i, j, k))

    def quad(self, i, j, k, l):
        self.f.extend((i, j, k, i, k, l))

    def stem(self, role, pts, radius, tone=0.18, facets=2):
        """A narrow, continuous branch with a ring at every attachment."""
        n = unit(pts[-1] - pts[0])
        e, d = frame(n)
        total = len(pts) - 1
        for side in range(facets):
            a = side * pi / facets
            across = e * cos(a) + d * sin(a)
            normal = unit(Y * 0.54 + np.cross(across, n))
            for j, p in enumerate(pts):
                k = j / total
                w = radius * (1.0 - 0.41 * k) * across
                i = self.vertex(p - w, normal, role, 0.0, k, tone + 0.21 * k)
                self.vertex(p + w, normal, role, 1.0, k, tone + 0.21 * k + 0.087)
                if j:
                    self.quad(i - 2, i - 1, i + 1, i)

    def strip(self, role, pts, widths, across, normal, tone=0.12, pressure=0.65):
        """Tapered brush stroke with a small transverse light difference."""
        trace = unit(across)
        n = unit(normal)
        total = len(pts) - 1
        for j, p in enumerate(pts[:-1]):
            u = j / total
            w = trace * widths[j]
            i = self.vertex(p - w, n - 0.273 * trace, role, 0.0, u, tone + pressure * u - 0.064)
            self.vertex(p + w, n + 0.273 * trace, role, 1.0, u, tone + pressure * u + 0.072)
            if j:
                self.quad(i - 2, i - 1, i + 1, i)
        i = self.vertex(pts[-1], n, role, 0.5, 1.0, tone + pressure)
        self.tri(i - 2, i - 1, i)

    def leaflet(self, role, base, tip, normal, width, tone, arch=0.0):
        """Wider shoulder at 56% of the arc, followed by a single sharp tip."""
        along = unit(tip - base)
        side = unit(np.cross(along, normal))
        if np.linalg.norm(side) < 0.95:
            side = frame(along)[0]
        self.strip(
            role,
            [base, lerp(base, tip, 0.555) + normal * arch, tip],
            [width * 0.16, width],
            side,
            normal,
            tone,
            0.533,
        )

    def validate(self):
        v = np.asarray(self.v, dtype="<f4")
        f = np.asarray(self.f, dtype="<u4")
        assert v.shape[1] == 12 and np.isfinite(v).all()
        assert len(f) % 3 == 0 and f.max() < len(v)
        assert np.min(np.linalg.norm(v[:, 3:6], axis=1)) > 0.998
        assert np.min(np.ptp(v[:, :3], axis=0)) > 0.01
        assert np.min(v[:, 1]) < 0.0 and np.max(v[:, 1]) > 0.033
        assert np.min(v[:, 6]) >= 0.0 and np.max(v[:, 6]) <= 1.0
        assert np.min(v[:, 8:]) >= 0.0 and np.max(v[:, 8:]) <= 1.0
        groups = np.floor(v[:, 7]).astype(np.int32)
        assert np.min(v[:, 7] - groups) > 0.049 and np.max(v[:, 7] - groups) < 0.951
        tri = f.reshape(-1, 3)
        assert np.ptp(groups[tri], axis=1).max() == 0
        p = v[tri, :3]
        twice_area = np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1)
        assert np.min(twice_area) > 1e-10, (self.lod, self.var, np.min(twice_area))
        data = struct.pack("<I", len(v)) + v.tobytes() + struct.pack("<I", len(f)) + f.tobytes()
        report = {
            "vertices": len(v),
            "triangles": len(f) // 3,
            "width_height_depth_m": np.round(np.ptp(v[:, :3], axis=0).astype(float), 4).tolist(),
            "top_m": round(float(v[:, 1].max()), 4),
            "roles": sorted(map(int, set(groups))),
            "parts": self.count,
            "shape": hashlib.sha256(v[:, :3].tobytes() + f.tobytes()).hexdigest(),
        }
        return data, report


def rockfern(m):
    """Rosette of bifurcate, partly curled sprays on a short rocky crown."""
    r = m.rng(11)
    phase = r.random() * tau
    rise = [0.117, 0.138, 0.101][m.var]
    reach = [0.159, 0.134, 0.185][m.var]
    swerve = [0.027, 0.017, 0.041][m.var] * axis(phase)
    count = [13, 12, 15][m.var] - (5 if m.lod else 0)
    stem0 = -Y * 0.037
    centre = Y * 0.037
    m.stem(WOOD, [stem0, Y * 0.008, centre], 0.018, 0.12, 3 if not m.lod else 2)
    for i in range(count):
        r = m.rng(42 + i)
        # Interleaved tiers stay legible in the far silhouette.
        a = phase + ANGLE * i + r.uniform(-0.116, 0.122)
        layer = (0.5 + (i * 5) % 11) / 11.0
        outward = axis(a)
        side = axis(a + pi / 2.0)
        w = reach * (0.662 + 0.53 * layer) * r.uniform(0.82, 1.05)
        h = rise * (1.106 - 0.59 * layer) * r.uniform(0.86, 1.17)
        n = unit(Y + 0.66 * outward + side * r.uniform(-0.22, 0.21))
        root = centre - Y * 0.018 * layer
        middle = root + outward * w * 0.367 + Y * h * 0.69 + swerve * 0.23
        fork = root + outward * w * 0.532 + Y * h * 0.83 + swerve * 0.36
        tone = r.uniform(0.032, 0.184) - layer * 0.063
        m.label("fans")
        m.strip(LEAF, [root, middle, fork], [0.008, 0.015], side, n, tone, 0.26)
        for hand in (-1, 1):
            split = hand * side
            mid = fork + outward * w * 0.187 + split * w * 0.132 + Y * h * 0.12 + swerve * 0.16
            joint = fork + outward * w * 0.257 + split * w * 0.176 + Y * h * 0.18 + swerve * 0.27
            col = tone + r.uniform(0.066, 0.229)
            if m.lod:
                tip = joint + outward * w * 0.212 + split * w * 0.134 + Y * h * 0.172
                m.strip(LEAF, [fork, mid, tip], [0.009, 0.029], side, n, col + 0.089, 0.641)
                continue
            m.strip(LEAF, [fork, mid, joint], [0.009, 0.016], side, n, col, 0.26)
            # A second Y fork and short green fingers fold over the edge.
            for j in range(3):
                sideward = split * (j - 1) * w * 0.116
                reach_tip = 0.152 + 0.105 * (j == 1) + r.uniform(-0.016, 0.031)
                tip = joint + outward * w * reach_tip + sideward + split * w * 0.056 + swerve * 0.27
                curl = (0.21 + 0.21 * (m.var == 1)) * (1.0 - layer) - 0.15 * layer
                tip += Y * h * (curl + r.uniform(-0.083, 0.076))
                b = lerp(joint, tip, 0.62) + outward * w * 0.037 + Y * 0.006
                width = 0.013 * (0.83 + 0.314 * (j == 1))
                direction = unit(side - outward * hand * (0.19 + 0.44 * (j - 1)))
                lv = unit(n + split * 0.31 * (j - 1))
                m.strip(
                    LEAF, [joint, b, tip], [width * 0.33, width], direction, lv, col + 0.148, 0.626
                )
                m.label("fork_tips")
    # A shorter ring folds inwards over the crown. Forked tips break the
    # radial symmetry of the outer layer and vary by rosette.
    for i in range(7 if not m.lod else 5):
        r = m.rng(1811 + i)
        a = phase + ANGLE * i + 1.929
        u = axis(a)
        side = axis(a + pi / 2.0)
        n = unit(Y + u * 0.36)
        h = rise * r.uniform(0.76, 1.34)
        w = reach * r.uniform(0.34, 0.701)
        root = centre - Y * 0.011
        elbow = centre + Y * h * 0.59 + u * w * 0.84
        hinge = centre + Y * h * 0.83 + u * w * 0.661
        front = centre + Y * h + u * w * 0.37
        m.strip(LEAF, [root, elbow, hinge], [0.014, 0.023], side, n, 0.162, 0.52)
        for hand in (-1, 1):
            tip = front + side * w * hand * 0.32 + Y * r.uniform(-0.009, 0.018)
            m.leaflet(LEAF, hinge, tip, n, 0.017 if not m.lod else 0.026, 0.425, 0.008)
        m.label("inward_fans")
    for i in range(7):
        a = phase + tau * i / 7.0
        u = axis(a)
        n = unit(Y + u * 0.44)
        tip = (
            centre
            + reach * u * (0.55 + 0.18 * sin(2.71 * i))
            + rise * Y * (0.37 + 0.24 * cos(1.71 * i))
        )
        m.leaflet(LEAF, centre, tip, n, 0.023 if not m.lod else 0.031, 0.086, 0.004)
        m.label("basal_blades")


def clubmat(m):
    """Lateral runners with staggered flattened scales and short upright spikes."""
    phase = m.rng(55).random() * tau
    count = [5, 5, 6][m.var] - (1 if m.lod else 0)
    pace = [0.044, 0.045, 0.041][m.var]
    for i in range(count):
        r = m.rng(86 + i)
        angle = phase + ANGLE * i + (r.random() - 0.5) * 0.331
        if m.var == 1 and i % 2 == 0:
            angle = phase + (i - 2) * 0.49
        outward = axis(angle)
        left = axis(angle + pi / 2.0)
        d = r.uniform(0.76, 1.08)
        size = pace * d
        bend = r.uniform(-0.62, 0.65)
        steps = [6, 7, 5][m.var]
        pts = []
        for j in range(steps + 1):
            t = j / steps
            h = 0.028 + 0.012 * sin(0.62 + j * 0.81 + i) + 0.004 * t
            if j == 0:
                h = -0.019
            if j == steps:
                h += 0.009
            p = (
                outward * j * size
                + left * (size * 0.61 * sin(3.21 * t) + bend * j * size * t)
                + Y * h
            )
            pts.append(p)
        tone = r.uniform(-0.023, 0.088)
        m.strip(
            FERN,
            pts,
            [0.009 if not m.lod else 0.013] * steps,
            left,
            Y + 0.36 * outward,
            tone + 0.19,
            0.462,
        )
        m.label("runners")
        for j, p in enumerate(pts[1:]):
            g = m.rng(1841 + i * 33 + j)
            tangent = unit(pts[j + 1] - pts[j] + outward * size)
            sign = 1 if (i + j) % 2 == 0 else -1
            normal = unit(Y + 0.36 * outward + 0.057 * sign * left)
            focal = 0.061 + 0.022 * sin((j + 1) * pi / steps)
            arm = unit(outward * 0.52 + left * sign + Y * g.uniform(0.12, 0.34))
            back = unit(outward * 0.91 - left * sign + Y * 0.24)
            second = p + back * focal * 0.874
            m.leaflet(FERN, p, second, normal, 0.019 if not m.lod else 0.029, tone + 0.236, 0.003)
            m.label("opposing_scales")
            if m.lod:
                # Broad sawteeth read as a continuous mat at walking distance.
                end = p + arm * focal
                across = unit(np.cross(arm, Y)) * 0.022
                i0 = m.vertex(p - across, normal, FERN, 0.0, 0.01, tone + 0.201)
                m.vertex(p + across, normal, FERN, 1.0, 0.04, tone + 0.22)
                m.vertex(end, normal, FERN, 0.5, 0.98, tone + 0.922)
                m.tri(i0, i0 + 1, i0 + 2)
                continue
            tip = p + arm * focal
            side = unit(np.cross(arm, Y))
            anchor = lerp(p, tip, 0.52) + Y * 0.012
            m.strip(FERN, [p, anchor, tip], [0.009, 0.015], side, normal, tone + 0.171, 0.692)
            for k, hand in enumerate((-1, 1, -1, 1)):
                pos = p if k < 2 else anchor
                direction = unit(arm * 0.73 + side * hand * (0.62 - 0.11 * (k // 2)))
                end = (
                    pos
                    + direction * focal * (0.67 - 0.113 * (k // 2))
                    + Y * (0.011 + 0.008 * (k % 2))
                )
                fold = unit(np.cross(direction, normal)) * 0.0128
                i0 = m.vertex(pos - fold, normal, FERN, 0.0, 0.014, tone + 0.201)
                m.vertex(pos + fold, normal, FERN, 1.0, 0.019, tone + 0.268)
                m.vertex(end, normal, FERN, 0.5, 0.98, tone + g.uniform(0.719, 0.972))
                m.tri(i0, i0 + 1, i0 + 2)
                m.label("scale_sprays")
            if j == steps - 1 or (j + i) % 4 == 2:
                # A slim terminal brush lifts the flat profile without a flower.
                v = p + tangent * 0.014 + Y * g.uniform(0.036, 0.073)
                m.strip(
                    FERN,
                    [p, lerp(p, v, 0.55) + outward * 0.007, v],
                    [0.006, 0.008],
                    left,
                    normal,
                    0.191,
                    0.717,
                )
                m.label("upright_tips")


def broad_blade(m, start, angle, length, height, lift, width, bias, phase):
    """Pleated, elliptic foliage cupped around a strong arched midrib."""
    along = axis(angle)
    left = axis(angle + pi / 2.0)
    n = unit(Y + 0.55 * along)
    samples = [0.0, 0.21, 0.39, 0.61, 0.824] if not m.lod else [0.0, 0.36, 0.74]
    offsets = [-1.0, -0.53, 0.0, 0.53, 1.0] if not m.lod else [-1.0, 0.0, 1.0]

    def spine(t):
        return (
            start
            + along * length * t
            + Y * (t * height + 4.0 * lift * t * (1.0 - t))
            + left * length * phase * t * t
        )

    for j, t in enumerate(samples):
        mid = spine(t)
        amp = width * (0.046 + 0.976 * (sin(pi * t) ** 0.812))
        # The axial highlights follow the form. Even an unlit leaf has a ridge.
        for k, rib in enumerate(offsets):
            serrate = (0.094 if abs(rib) > 0.97 else 0.0) * sin(phase * 6 + t * 12.0)
            rise = (0.137 * abs(rib) - 0.066 * (k % 2) + 0.066 * (rib == 0.0)) * amp
            p = mid + left * rib * amp * (1.0 + serrate) + Y * rise + along * amp * 0.091 * abs(rib)
            light = bias + 0.45 * t + (0.282 if rib == 0.0 else 0.114 * abs(rib)) - 0.117 * (k % 2)
            norm = n - 0.531 * left * rib + along * (t - 0.5) * 0.51
            idx = m.vertex(p, norm, LEAF, rib * 0.5 + 0.5, t, light)
            if j and k:
                z = idx - len(offsets)
                m.quad(z - 1, z, idx, idx - 1)
    tip = m.vertex(spine(1.0), n, LEAF, 0.5, 1.0, bias + 0.691)
    for k in range(tip - len(offsets), tip - 1):
        m.tri(k, k + 1, tip)


def hosta_bell(m, base, direction, size, phase):
    """A drooping lilac tube with a flared, notched rim."""
    n = unit(direction)
    front, left = frame(n)
    size_factor = 1.28 if m.lod else 1.0
    end = base + n * size - Y * size * 0.096
    throat = lerp(base, end, 0.606) + Y * size * 0.059
    k = m.vertex(base, n, VIOLET, 0.5, 0.0, 0.081)
    if m.lod:
        for i in range(6):
            a = phase + i * tau / 6.0
            side = cos(a) * front + sin(a) * left
            m.vertex(
                end + side * size * 0.417 * size_factor, n + side * 0.21, VIOLET, i % 2, 0.99, 0.883
            )
        for i in range(6):
            m.tri(k, k + 1 + i, k + 1 + (i + 1) % 6)
        return
    for i in range(6):
        a = phase + i * tau / 6.0
        side = cos(a) * front + sin(a) * left
        m.vertex(throat + side * size * 0.182, n * 0.23 + side, VIOLET, i % 2, 0.46, 0.376)
    for i in range(12):
        a = phase + i * tau / 12.0
        side = cos(a) * front + sin(a) * left
        r = 0.397 if i % 2 else 0.278
        lean = 0.101 if i % 2 else -0.127
        pos = end + side * size * r + n * size * lean
        m.vertex(
            pos,
            n + side * 0.42,
            VIOLET,
            0.54 if i % 2 else 0.06,
            0.985 if i % 2 else 0.722,
            0.91 if i % 2 else 0.606,
        )
    for i in range(6):
        base0 = k + 1 + i
        base1 = k + 1 + (i + 1) % 6
        outer = k + 7 + 2 * i
        next_outer = k + 7 + (2 * i + 2) % 12
        m.tri(k, base0, base1)
        m.tri(base0, outer, outer + 1)
        m.tri(base0, outer + 1, base1)
        m.tri(base1, outer + 1, next_outer)
    # A single pale pistil remains visible from below.
    p = end + n * size * 0.153
    i = m.vertex(throat, n, IVORY, 0.5, 0.081, 0.57)
    m.vertex(p + left * size * 0.039, n, IVORY, 0.0, 0.969, 0.953)
    m.vertex(p - left * size * 0.039, n, IVORY, 1.0, 0.969, 0.953)
    m.tri(i, i + 1, i + 2)


def hosta(m):
    phase = m.rng(351).random() * tau
    count = [11, 13, 10][m.var] - (4 if m.lod else 0)
    for i in range(count):
        r = m.rng(303 + i)
        angle = phase + ANGLE * i + r.uniform(-0.137, 0.156)
        d = ((i * 5) % 13 + 0.5) / 13.0
        size = [0.901, 0.998, 0.911][m.var] * r.uniform(0.918, 1.104)
        root = axis(angle) * 0.023 - Y * 0.034
        length = size * (0.181 + 0.246 * d)
        height = size * (0.438 - 0.367 * d)
        lift = size * (0.034 + 0.093 * d)
        width = size * r.uniform(0.076, 0.124) * (1.26 if m.lod else 1.0)
        broad_blade(
            m,
            root,
            angle,
            length,
            height,
            lift,
            width,
            r.uniform(0.089, 0.322) - d * 0.129,
            r.uniform(-0.27, 0.263),
        )
        m.label("pleated_leaves")
    count = [2, 3, 2][m.var]
    for i in range(count):
        r = m.rng(418 + i)
        angle = phase + ANGLE * i
        along = axis(angle)
        d = 1.0 if i == 0 else r.uniform(0.77, 0.935)
        height = [0.609, 0.664, 0.559][m.var] * d
        sway = along * r.uniform(0.057, 0.158) + axis(phase) * 0.046
        head_count = [5, 6, 4][m.var] - (2 if m.lod else 0)
        points = [-Y * 0.034, Y * height * 0.43 + sway * 0.21]
        for j in range(head_count):
            t = 0.668 + 0.332 * j / max(head_count - 1, 1)
            points.append(Y * (height * t) + sway * (t * t))
        m.stem(LEAF, points, 0.009 if not m.lod else 0.012, 0.257, 2)
        m.label("flowering_stalks")
        for j, node in enumerate(points[2:]):
            g = m.rng(4988 + i * 12 + j)
            t = (j + 0.5) / head_count
            a = angle + j * ANGLE
            out = axis(a)
            joint = node + out * g.uniform(0.018, 0.034) + Y * g.uniform(0.006, 0.021)
            m.stem(LEAF, [node, joint], 0.0046, 0.376, 2)
            direction = out + Y * (-0.91 + 1.15 * t)
            size = g.uniform(0.071, 0.104) * (1.157 - 0.33 * t)
            hosta_bell(m, joint, direction, size, a)
            m.label("trumpets")


def woody(m, pts, radius, tone):
    """A faceted brown shaft, tapered continuously into its smaller forks."""
    if m.lod:
        m.stem(WOOD, pts, radius * 1.23, tone, 2)
        return
    n = unit(pts[-1] - pts[0])
    front, left = frame(n)
    count = 5
    k = len(m.v)
    for j, p in enumerate(pts):
        t = j / (len(pts) - 1)
        for i in range(count):
            angle = tau * i / count
            u = front * cos(angle) + left * sin(angle)
            v = p + u * radius * (1.0 - t * 0.62)
            m.vertex(
                v, u + Y * 0.23, WOOD, i / (count - 1), t, tone + 0.146 * t + 0.091 * cos(angle)
            )
        if j > 0:
            s = k + j * count
            for i in range(count):
                lo = s + i
                hi = s + (i + 1) % count
                m.quad(lo - count, hi - count, hi, lo)


def white_spray(m, base, n, scale, phase, seed):
    """A compact taper of clustered, off-white flowers facing in several directions."""
    front, left = frame(n)
    length = 0.207 * scale
    tip = base + n * length
    m.stem(LEAF, [base, tip], 0.006, 0.36, 1)
    count = 19 if not m.lod else 7
    for j in range(count):
        g = m.rng(seed + j)
        t = (j + 0.6) / count
        a = phase + j * ANGLE + g.uniform(-0.2, 0.2)
        u = front * cos(a) + left * sin(a)
        across = front * (-sin(a)) + left * cos(a)
        axis_local = unit(u * (1.0 - 0.49 * t) + n * (0.369 + 0.471 * t))
        ring = unit(np.cross(across, axis_local))
        foot = lerp(base, tip, t)
        size = scale * g.uniform(0.025, 0.034) * (1.13 - 0.28 * t) * (1.72 if m.lod else 1.0)
        length_flower = scale * (0.081 - 0.039 * t)
        end = foot + axis_local * length_flower
        # The elongated inner face also acts as the short flower attachment.
        k = m.vertex(foot, axis_local, IVORY, 0.5, 0.0, 0.245)
        lobes = 5 if not m.lod else 4
        for r in range(lobes):
            angle = 2.731 * j + tau * r / lobes
            v = ring * cos(angle) + across * sin(angle)
            p = end + v * size + axis_local * size * g.uniform(-0.18, 0.27)
            m.vertex(p, axis_local + v * 0.49, IVORY, r % 2, g.uniform(0.779, 0.997), 0.93)
        for r in range(lobes):
            m.tri(k, k + 1 + r, k + 1 + (r + 1) % lobes)
        if not m.lod and j % 2 == 0:
            # One warm point contrasts with the cooler, nearly white cup.
            k = m.vertex(end + ring * size * 0.14, axis_local, FILAMENT, 0.5, 0.2, 0.17)
            m.vertex(
                end - ring * size * 0.34 + across * size * 0.33,
                axis_local,
                FILAMENT,
                0.0,
                0.88,
                0.97,
            )
            m.vertex(
                end - ring * size * 0.34 - across * size * 0.33,
                axis_local,
                FILAMENT,
                1.0,
                0.88,
                0.97,
            )
            m.tri(k, k + 1, k + 2)
        m.label("white_florets")
    m.label("flower_clusters")


def rhodo(m):
    """Evergreen Rhododendron micranthum motif with 2 or 3 shoots per node."""
    phase = m.rng(151).random() * tau
    scale = [0.961, 1.078, 0.871][m.var]
    basal = [3, 4, 3][m.var]
    for i in range(basal):
        r = m.rng(611 + i)
        a = phase + ANGLE * i
        out = axis(a)
        radial_length = scale * r.uniform(0.164, 0.259)
        h = scale * r.uniform(0.594, 0.776)
        waist = (
            Y * h * (0.38 + 0.104 * sin(i * 1.72))
            + out * radial_length * 0.706
            + axis(a + 1.52) * 0.064
        )
        node = Y * h + out * radial_length + axis(phase) * 0.085
        start = out * 0.053 - Y * 0.078
        woody(m, [start, waist, node], 0.024 * scale, 0.14)
        m.label("basal_stems")
        forks = 2 + (i + m.var) % 2
        m.label("two_way_nodes" if forks == 2 else "three_way_nodes")
        # Shorter sprays fill the lower crown while keeping a readable fork.
        for j in range(2):
            z = m.rng(3173 + i * 8 + j)
            bearing = a + (1 if j == 0 else -1) * z.uniform(0.71, 1.511)
            side = axis(bearing)
            base = waist
            side_height = z.uniform(0.147, 0.246) + (0.211 if (i + j) % 2 == 0 else 0.0)
            branch = base + Y * side_height * scale + side * z.uniform(0.269, 0.414) * scale
            mid = lerp(base, branch, 0.45) + Y * 0.021 + out * 0.076
            woody(m, [base, mid, branch], 0.014 * scale, 0.228)
            m.label("low_sprays")
            for k in range(13 if not m.lod else 6):
                rnd = m.rng(32198 + i * 100 + j * 21 + k)
                t = rnd.uniform(0.07, 1.0)
                root = lerp(mid, branch, t)
                d = axis(bearing + ANGLE * k)
                tip = root + scale * (
                    d * rnd.uniform(0.151, 0.244) + Y * rnd.uniform(-0.087, 0.163)
                )
                n = unit(Y + 0.73 * d)
                w = rnd.uniform(0.042, 0.068) * scale * (1.48 if m.lod else 1.0)
                m.leaflet(LEAF, root, tip, n, w, rnd.uniform(-0.038, 0.169), 0.027)
                m.label("lower_leaves")
        # A lower fan conceals the joins with smaller glossy leaf sprays.
        for j in range(10 if not m.lod else 4):
            g = m.rng(1301 + i * 33 + j)
            root = lerp(waist, node, g.uniform(0.032, 0.881))
            direction = axis(a + ANGLE * j)
            tip = (
                root
                + direction * g.uniform(0.161, 0.264) * scale
                + Y * scale * g.uniform(-0.035, 0.166)
            )
            m.leaflet(LEAF, root, tip, unit(Y + direction * 0.41), 0.043 * scale, 0.119, 0.022)
        for j in range(forks):
            g = m.rng(7213 + i * 8 + j)
            b = a + (-1.162 + 2.254 * j / (forks - 1)) + g.uniform(-0.33, 0.33)
            v = axis(b)
            height = scale * g.uniform(0.29, 0.545)
            top = node + Y * height + v * scale * g.uniform(0.211, 0.347)
            bend = node + Y * height * 0.506 + v * scale * 0.136 + axis(b + 0.93) * 0.056
            woody(m, [node, bend, top], 0.013 * scale, 0.236)
            for k in range(18 if not m.lod else 8):
                z = m.rng(2201 + i * 100 + j * 24 + k)
                t = [1.0, 0.478, 0.071, 0.795, 0.236][k % 5] + z.uniform(-0.057, 0.011)
                anchor = lerp(bend, top, min(1.0, t))
                u = axis(b + k * ANGLE + z.uniform(-0.28, 0.256))
                reach = scale * z.uniform(0.15, 0.256)
                tip = anchor + u * reach + Y * scale * z.uniform(-0.084, 0.157)
                normal = unit(Y + u * 0.58 + v * 0.28)
                width = z.uniform(0.036, 0.057) * scale * (1.46 if m.lod else 1.0)
                tone = z.uniform(-0.066, 0.174)
                m.leaflet(LEAF, anchor, tip, normal, width, tone, z.uniform(0.017, 0.041))
                m.label("terminal_leaves")
            # Keep some tips leafy instead of covering every shoot in white.
            flowering = j == 0 or (i + j + m.var) % 3 != 0
            if flowering:
                orientation = unit(Y + v * 0.45 + axis(phase) * 0.26)
                white_spray(
                    m, top, orientation, scale * g.uniform(0.81, 1.09), b, 88121 + i * 401 + j * 31
                )


def lily(m, base, n, size, phase, seed):
    """Six recurved golden tepals with overlapping widths and distinct stamens."""
    front, left = frame(n)
    for i in range(6):
        r = m.rng(seed + i)
        a = phase + i * tau / 6.0
        d = front * cos(a) + left * sin(a)
        side = left * cos(a) - front * sin(a)
        width = size * (0.216 if i % 2 == 0 else 0.319) * r.uniform(0.93, 1.116)
        end = base + size * (n * r.uniform(0.39, 0.73) + d * r.uniform(0.991, 1.117))
        throat = base + size * (n * 0.562 + d * 0.237)
        lip = base + size * (n * 0.876 + d * 0.683)
        normal = unit(n - d * 0.431 + Y * 0.33)
        tone = 0.12 + 0.08 * (i % 2)
        if m.lod:
            m.strip(GOLD, [base, lip, end], [width * 0.222, width * 1.41], side, normal, tone, 0.83)
        else:
            p = lerp(lip, end, 0.5) + n * size * 0.073
            m.strip(
                GOLD,
                [base, throat, lip, p, end],
                [width * 0.19, width * 0.664, width, width * 0.807],
                side,
                normal,
                tone,
                0.81,
            )
            # Narrow filaments project beyond the tube in silhouettes seen obliquely.
            end_pistil = base + size * (n * (1.032 + 0.06 * (i % 2)) + d * 0.251) + Y * size * 0.181
            k = m.vertex(base, n, IVORY, 0.5, 0.04, 0.32)
            m.vertex(end_pistil - side * size * 0.023, n, IVORY, 0.0, 1.0, 0.976)
            m.vertex(end_pistil + side * size * 0.023, n, IVORY, 1.0, 1.0, 0.976)
            m.tri(k, k + 1, k + 2)
            k = m.vertex(end_pistil + d * size * 0.059, n, FILAMENT, 0.5, 0.07, 0.129)
            m.vertex(
                end_pistil - d * size * 0.058 - side * size * 0.041, n, FILAMENT, 0.0, 0.962, 0.443
            )
            m.vertex(
                end_pistil - d * size * 0.058 + side * size * 0.041, n, FILAMENT, 1.0, 0.969, 0.528
            )
            m.tri(k, k + 1, k + 2)
    m.label("orange_blooms")


def daylily(m):
    """A spreading fountain of long, narrow leaves below orange summer flowers."""
    phase = m.rng(772).random() * tau
    side = axis(phase + pi * 0.5)
    scale = [0.948, 1.05, 0.884][m.var]
    for i in range(24 if not m.lod else 15):
        r = m.rng(917 + i)
        # Multiple two-ranked fans with a few narrow emerging inner leaves.
        centre = side * ((i % 3) - 1) * 0.063
        a = phase + pi * (i % 2) + 0.633 * ((i % 3) - 1) + r.uniform(-0.311, 0.312)
        u = axis(a)
        across = axis(a + pi / 2.0)
        d = ((i * 7) % 23 + 0.3) / 23.0
        reach = scale * r.uniform(0.281, 0.491) * (0.468 + 0.833 * d)
        end_h = scale * (0.616 - 0.566 * d) * r.uniform(0.86, 1.11)
        arch = scale * (0.097 + 0.161 * d)
        root = centre + u * 0.039 - Y * 0.043
        width = r.uniform(0.018, 0.039) * scale * (1.31 if m.lod else 1.0)
        cuts = [0.0, 0.257, 0.5, 0.707, 0.883, 1.0] if not m.lod else [0.0, 0.475, 0.76, 1.0]
        pts = []
        widths = []
        for t in cuts:
            p = (
                root
                + u * reach * (t * (0.311 + 0.689 * t))
                + Y * t * (end_h + 4.0 * arch * (1.0 - t))
            )
            pts.append(p + across * reach * 0.17 * t * t)
            widths.append(width * (0.57 + 0.586 * sin(pi * t)) * (1.0 - 0.56 * t * t))
        normal = unit(Y * 0.561 + u * 0.758)
        m.strip(HERB, pts, widths, across, normal, r.uniform(0.026, 0.238), 0.622)
        m.label("arching_leaves")
    for i in range([3, 3, 2][m.var]):
        g = m.rng(4041 + i)
        a = phase + ANGLE * i
        u = axis(a)
        h = scale * g.uniform(0.665, 0.807)
        root = u * 0.04 - Y * 0.044
        mid = root + Y * h * 0.496 + u * 0.044
        head = root + Y * h + u * g.uniform(0.109, 0.201)
        joint = lerp(mid, head, 0.743)
        m.stem(LEAF, [root, mid, joint, head], 0.011, 0.169, 2)
        axis_bloom = unit(u + Y * g.uniform(0.42, 0.91))
        lily(m, head, axis_bloom, 0.122 * scale * g.uniform(0.883, 1.06), a, 5791 + i * 71)
        for j in range(2 if not m.lod else 1):
            v = axis(a + (0.971 if j == 0 else -0.992))
            p = joint + v * 0.062 + Y * (0.115 + 0.034 * j)
            m.stem(LEAF, [joint, p], 0.008, 0.27, 2)
            if i == 1 and j == 0:
                lily(m, p, unit(v + Y * 0.741), 0.098 * scale, a + 0.77, 71431 + i * 131)
            else:
                end = p + scale * (Y * 0.094 + v * 0.079)
                m.strip(
                    GOLD,
                    [p, lerp(p, end, 0.54), end],
                    [0.006, 0.021],
                    axis(a + pi / 2),
                    unit(Y + v),
                    0.16,
                    0.65,
                )
                m.label("buds")


JOBS = {
    "rockfern": rockfern,
    "clubmat": clubmat,
    "hosta": hosta,
    "rhodo": rhodo,
    "daylily": daylily,
}


def build(dest):
    report = {}
    seen = set()
    for name, make in JOBS.items():
        for variant in range(3):
            previous = None
            for lod in range(2):
                mesh = Geometry(lod, variant)
                make(mesh)
                data, details = mesh.validate()
                key = f"{name}_{lod}_{variant}"
                assert details["shape"] not in seen
                seen.add(details["shape"])
                if previous is not None:
                    assert details["triangles"] < previous
                previous = details["triangles"]
                report[key] = details
                (dest / (key + ".bin")).write_bytes(data)
        print(
            name,
            [report[f"{name}_0_{v}"]["triangles"] for v in range(3)],
            [report[f"{name}_1_{v}"]["triangles"] for v in range(3)],
        )
    assert len(seen) == 30
    (dest / "geometry.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    build(Path(sys.argv[1]))
