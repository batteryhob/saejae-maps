"""Fit A's a_l1 out of F's own stones.

A drops 30 degrees onto a floor people walk across, so F's span cannot simply be scaled
to it. The masonry of f.glb is taken apart along its ring instead. The ring stones follow
A's lopsided arch by arc length, the rubble above them is seated between that arch and the
sloping coping, and the landing the map adds at the river end is faced with the same rubble.
Relief, joints and paint stay F's.

Work in map metres: s runs from the ledge to the river, y is height, v is across the
deck with + downstream. The GLB is sheared at the end to suit bridge.gd, which lays
+X along the slope and keeps Y plumb.
"""

import argparse
import sys
from pathlib import Path

import fast_simplification as fs
import numpy as np
from scipy.interpolate import LinearNDInterpolator, PchipInterpolator
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "gwan"))
import common
import fit

HONGYE = Path(__file__).resolve().parents[2] / "hongye"

# maps/a_data.gd a_l1, and the landing that src/geo/solids.gd _toe() adds to it.
LENGTH, TOP, DROP = 11.761374, 8.7, 6.85
GRADE = DROP / LENGTH
TIP, SIDE = 0.5, (0.72**2 - GRADE**2) ** 0.5  # fall per metre past the ends, and beside the low end
WING = 9.60  # front of the landing. Its collision starts between s 9.46 and 9.76
COPING = 0.06  # depth kept at full size, so F's kerb and paving stay flush with the slab
RING = 0.50  # thickest the ring gets, down the ledge side
SCALE = 0.70  # F's stones on the landing, close to the size they come to on the span
BREAK = 0.18  # how far back the landing's edge is worn
SLIDE, LOW_ENDS = 0.14, (2.6, 3.4)  # how far the front's low ends slide down the slope, and the offsets that takes hold over
TUCK, FLUSH = 0.14, 0.006  # how far the sills start under what they meet, and their height over the map's slab
# Ground under the deck, measured in the map. Stones well inside it are dropped.
GROUND = np.array(
    [[-1, 8.55], [0, 8.45], [0.5, 7.2], [1, 5.72], [1.5, 4.15], [2, 3.2], [2.5, 2.4], [3, 1.72], [3.5, 1.6], [12, 1.66], [13, 1.3]]
)

# F's ring, traced on f.glb: the edge of its soffit and the joint behind the ring stones.
F_SOFFIT = [
    (-6.25, -9.7), (-6.15, -7.7), (-6.0, -7.0), (-5.75, -6.0), (-5.45, -5.0), (-5.0, -4.0), (-4.5, -3.15), (-4.0, -2.5),
    (-3.5, -2.1), (-3.0, -1.85), (-2.5, -1.6), (-2.0, -1.42), (-1.5, -1.36), (-1.0, -1.33), (-0.3, -1.27), (0.2, -1.36),
    (0.7, -1.55), (1.3, -1.75), (1.8, -2.0), (2.4, -2.45), (3.0, -3.2), (3.5, -4.0), (4.0, -5.1), (4.4, -6.2), (4.6, -7.2),
    (4.65, -7.7), (4.7, -9.7),
]  # fmt: skip
F_BACK = [
    (-7.1, -9.7), (-7.0, -7.6), (-6.85, -7.0), (-6.55, -6.0), (-6.2, -4.9), (-5.9, -4.1), (-5.5, -3.1), (-5.0, -2.15),
    (-4.6, -1.65), (-4.25, -1.35), (-3.6, -1.0), (-2.9, -0.72), (-2.55, -0.52), (-2.3, -0.2), (-1.8, -0.13), (0.2, -0.13),
    (0.35, -0.3), (1.0, -0.76), (1.6, -0.88), (2.2, -1.1), (2.6, -1.4), (3.0, -1.85), (3.5, -2.55), (4.0, -3.4), (4.35, -4.1),
    (4.75, -5.2), (5.05, -6.0), (5.3, -6.7), (5.4, -7.4), (5.5, -9.7),
]  # fmt: skip
# A's soffit, as station and depth below the deck. The path runs under s 5.4-6.1 and needs 3 m.
# From s 7.9 the stone stays just inside the underside that hongye/shoulder.gd blocks.
CREST, WEST, LOW, FALL = 6.2, 2.54, 0.505, 5.1
HAUNCH = np.radians(np.linspace(90, 6, 15))
A_SOFFIT = [(WEST - 0.02, LOW + FALL + 2.0)]
A_SOFFIT += list(zip(CREST - (CREST - WEST) * np.sin(HAUNCH), LOW + FALL * (1 - np.cos(HAUNCH))))
A_SOFFIT += [(CREST, LOW), (7.0, 0.495), (7.9, 0.505), (8.49, 0.585), (9.0, 0.695), (9.28, 0.84), (9.42, 1.10), (9.48, 1.6), (9.50, 2.4), (9.51, 4.4)]
# Which stone goes where: F's soffit stations and A's, matched along the two arcs.
MATCH_F = [-6.15, -2.5, 0.25, 2.4, 4.0, 4.65]
MATCH_A = [WEST, 5.25, 6.75, 8.30, 9.47, 9.505]

smooth = fit.smooth


def deck(s):
    return TOP - GRADE * np.asarray(s, float)


def walk(s, v=0.0):
    """Top of the map's own slab and its landings."""
    s, v = np.asarray(s, float), np.abs(np.asarray(v, float))
    y = np.where(s < 0, TOP + TIP * s, np.where(s > LENGTH, TOP - DROP - TIP * (s - LENGTH), deck(s)))
    return y - np.where(s < 0, TIP, SIDE) * np.maximum(v - 1.0, 0.0)


# --- F's stones --------------------------------------------------------------


def quarry(path):
    """F's closed shell with its paint, less the wash that fit.py lays for depth and undersides."""
    g, access, _ = fit._glb(path.read_bytes())
    points, normals, paint, faces, count = [], [], [], [], 0
    for node in g["nodes"]:
        (prim,) = g["meshes"][node["mesh"]]["primitives"]
        at = prim["attributes"]
        points.append(access(at["POSITION"]))
        normals.append(access(at["NORMAL"]))
        paint.append(access(at["COLOR_0"])[:, 0])
        faces.append(access(prim["indices"]).reshape(-1, 3).astype(int) + count)
        count += len(points[-1])
    points, first, ids = np.unique(np.vstack(points), axis=0, return_index=True, return_inverse=True)
    points, n = points.astype(float), np.vstack(normals)[first].astype(float)
    x, y, z = points.T
    c = np.concatenate(paint)[first].astype(float) ** (1 / 1.85)
    c += 0.14 * smooth(0.4, 4.0, -y) + 0.15 * smooth(0.1, 0.8, -n[:, 1])
    c += 0.06 * (1.0 - smooth(0.5, 1.64, abs(z))) * (1.0 - smooth(-1.0, 0.0, y))
    return points, n, np.clip(c, 0.2, 1.0), ids[np.vstack(faces)]


def cut(p, c, f, g):
    """Split the faces that g changes sign across, so they can fold there."""
    above = g > 0
    crossed = above[f].any(axis=1) & ~above[f].all(axis=1)
    t = f[crossed]
    lone = np.where(above[t].sum(axis=1) == 1, above[t].argmax(axis=1), (~above[t]).argmax(axis=1))
    a, b, d = np.take_along_axis(t, (lone[:, None] + [0, 1, 2]) % 3, axis=1).T
    ends, at = np.unique(np.sort(np.r_[np.c_[a, b], np.c_[a, d]], axis=1), axis=0, return_inverse=True)
    i, j = ends.T
    w = np.clip(g[i] / (g[i] - g[j]), 0.02, 0.98)  # never a sliver
    m, n = at.reshape(2, -1) + len(p)
    p = np.r_[p, p[i] + (p[j] - p[i]) * w[:, None]]
    return p, np.r_[c, c[i] + (c[j] - c[i]) * w], np.r_[f[~crossed], np.c_[a, m, n], np.c_[m, b, d], np.c_[m, d, n]]


class Arc:
    """A soffit line by arc length, with normals out of the opening."""

    def __init__(self, points):
        points = np.asarray(points, float)
        run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]
        fine = np.linspace(0, run[-1], 3000)
        line = np.c_[PchipInterpolator(run, points[:, 0])(fine), PchipInterpolator(run, points[:, 1])(fine)]
        self.run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
        self.line = line
        along = common.unit(np.gradient(line, axis=0))
        self.out = np.c_[-along[:, 1], along[:, 0]]

    def at(self, t):
        pick = lambda a: np.c_[np.interp(t, self.run, a[:, 0]), np.interp(t, self.run, a[:, 1])]
        return pick(self.line), common.unit(pick(self.out))

    def station(self, x):
        return np.interp(x, self.line[:, 0], self.run)

    def locate(self, p):
        """Arc length and height off the line of every point."""
        _, i = cKDTree(self.line).query(p)
        away, out = p - self.line[i], self.out[i]
        along = np.c_[out[:, 1], -out[:, 0]]
        return self.run[i] + np.sum(away * along, axis=1), np.sum(away * out, axis=1)


class Seat:
    """Carries F's walls, (x, y, v) with the deck at y 0, onto A's (s, height, v)."""

    def __init__(self):
        self.f = Arc(F_SOFFIT)
        self.a = Arc([(s, deck(s) - d) for s, d in A_SOFFIT])
        self.t = np.linspace(0, self.f.run[-1], 700)
        p, p_out = self.f.at(self.t)
        q, q_out = self.a.at(self.along(self.t))

        # How thick the ring is. On F, out to the joint behind it. On A, until the coping cuts it short.
        reach = np.linspace(0.0, 2.4, 481)
        x, y = (p[:, i, None] + p_out[:, i, None] * reach for i in (0, 1))
        back = np.array(F_BACK)
        past = (y > np.interp(x, *back.T)) | (x < back[0, 0]) | (x > back[-1, 0])
        self.thick_f = gaussian_filter(reach[np.argmax(past, axis=1)], 4)
        rise = q_out[:, 1] + GRADE * q_out[:, 0]
        room = np.full(len(q), np.inf)
        room[rise > 0.05] = ((deck(q[:, 0]) - COPING - 0.02 - q[:, 1])[rise > 0.05]) / rise[rise > 0.05]
        self.thick_a = np.minimum(RING - 0.10 * smooth(CREST, 9.0, q[:, 0]), room)

        # The rubble. Each column of F stays over its own spot on the ring's back, down to the depth there.
        f_back, a_back = p + p_out * self.thick_f[:, None], q + q_out * self.thick_a[:, None]
        onward = lambda x: np.r_[True, np.diff(np.maximum.accumulate(x)) > 1e-6]
        keep = onward(f_back[:, 0]) & onward(a_back[:, 0])
        f_back, a_back = f_back[keep], a_back[keep]
        beyond = lambda a: np.r_[np.full(5, a[0]), a, np.full(3, a[-1])]
        self.x = np.r_[-13.3, -12.5, -12.042, -9.4, -8.3, f_back[:, 0], 12.042, 12.5, 13.3]
        self.s = np.r_[-0.75, -0.45, 0.0, 0.36, 1.16, a_back[:, 0], LENGTH, LENGTH + 0.45, LENGTH + 0.75]
        self.depth_f = beyond(-f_back[:, 1])
        self.depth_a = beyond(deck(a_back[:, 0]) - a_back[:, 1])

    def along(self, t):
        f = np.r_[0.0, self.f.station(MATCH_F), self.f.run[-1]]
        a = np.r_[0.0, self.a.station(MATCH_A), self.a.run[-1]]
        return PchipInterpolator(f, a)(t)

    def __call__(self, x, y, v):
        t, lift = self.f.locate(np.c_[x, y])
        t = np.clip(t, 0, self.f.run[-1])
        thick = np.interp(t, self.t, self.thick_f)
        p, out = self.a.at(self.along(t))
        ring = p + out * (lift * np.interp(t, self.t, self.thick_a) / thick)[:, None]
        s, below = np.interp(x, self.x, self.s), -y
        # F's coping stones hang 2 to 25 cm. Under a ring this thin they are dressed to an even lip.
        lip = (abs(v) > 1.03) & (below > 0.02) & (below < 0.26)
        below = np.where(lip, 0.03 + 0.15 * (below - 0.02), below)
        room = np.interp(x, self.x, self.depth_a) - COPING
        ratio = room / (np.interp(x, self.x, self.depth_f) - COPING)
        rubble = np.c_[s, deck(s) - np.where(below < COPING, below, COPING + (below - COPING) * ratio)]
        stone = (lift < thick) & (below > COPING)
        # Rubble left with no room between ring and coping lies flush, or its relief folds into slivers.
        flush = (1 - smooth(0.08, 0.35, np.minimum(room, ratio))) * (~stone & ~lip & (below > 0.02) & (abs(v) > 0.8))
        v = v + (np.sign(v) * 0.95 - v) * flush
        return np.c_[np.where(stone[:, None], ring, rubble), v]


def span(p, c, f):
    """The bridge itself."""
    for end in (-12.042, 12.042):
        p, c, f = cut(p, c, f, p[:, 0] - end)
    x, y, z = p.T
    y = y + np.maximum(abs(x) - 12.042, 0.0) * 0.60  # undo the ends fit.py tucked into F's banks
    s, h, v = Seat()(x, y, np.sign(z) * np.where(abs(z) < 1.5, abs(z) / 1.5, 1.0 + 0.42 * (abs(z) - 1.5))).T
    # The coping beds down where the landing starts. The last paving comes level with the sill, and both ends dive under.
    h -= SIDE * np.maximum(abs(v) - 1.0, 0.0) * smooth(9.4, 9.9, s)
    h += (walk(s, v) + FLUSH - h) * smooth(LENGTH - 0.4, LENGTH, s) * (deck(s) - h < 0.12)
    h -= (GRADE + 3.0) * np.maximum(-s, 0.0) + 3.0 * np.maximum(s - LENGTH, 0.0)
    # Cut away what lies deep in the ground or inside the landing.
    floor = np.interp(s, *GROUND.T) - 0.45
    clear = h - np.where(s > WING + 0.12, np.maximum(floor, walk(s, v) - 0.32), floor)
    q, c, f = cut(np.c_[s, h, v, clear], c, f, clear)
    f = f[q[f, 3].mean(axis=1) > 0]
    # What dives gets corners of its own, or its slope would darken the last paving.
    f[abs(q[f, 0].mean(axis=1) - LENGTH / 2) > LENGTH / 2] += len(q)
    return np.r_[q, q][:, :3], np.r_[c, c], f


# --- the landing -------------------------------------------------------------


class Wall:
    """F's downstream wall as relief and paint, sampled in its own metres."""

    STEP = 0.025

    def __init__(self, p, n, c):
        x, y, z = p.T
        front = (z > 1.0) & (n[:, 2] > 0.15) & (y < -0.25)
        look = LinearNDInterpolator(p[front][:, :2], np.c_[z, c][front])
        grid = np.meshgrid(np.arange(-11.0, 10.0, self.STEP), np.arange(-7.4, -0.3, self.STEP), indexing="ij")
        face, paint = np.moveaxis(look(*grid), -1, 0)
        good = np.isfinite(face)
        blur = lambda a: gaussian_filter(np.where(good, a, 0.0), 0.6 / self.STEP)
        self.level = blur(face) / np.maximum(blur(good * 1.0), 1e-3)
        self.lift = np.where(good, face - self.level, 0.0)
        self.paint = np.where(good, paint, 0.85)

    def _at(self, table, x, y):
        return map_coordinates(table, np.array([(x + 11.0) / self.STEP, (y + 7.4) / self.STEP]), order=1, mode="nearest")

    def plane(self, x, y):
        """The wall's general face, which leans and bows under the stones."""
        return self._at(self.level, x, y)

    def __call__(self, x, y):
        return self._at(self.lift, x, y), self._at(self.paint, x, y)


def drape(base, lift, paint, count, up):
    """A sheet of rubble: a grid of points, pushed along its own normals and thinned like the sculpts."""
    along, across = np.gradient(base, axis=0), np.gradient(base, axis=1)
    n = common.unit(np.cross(along, across))
    n *= np.sign(np.sum(n * up, axis=-1).mean())
    points = (base + n * lift[..., None]).reshape(-1, 3)
    idx = np.arange(len(points)).reshape(base.shape[:2])
    a, b, c, d = idx[:-1, :-1].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel(), idx[:-1, 1:].ravel()
    faces = np.r_[np.c_[a, b, c], np.c_[a, c, d]]
    face = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    if np.sum(face * n.reshape(-1, 3)[faces[:, 0]]) < 0:
        faces = faces[:, ::-1]
    q, f = fs.simplify(points.copy(), faces.astype(np.int32), target_count=count, agg=5.0)
    _, near = cKDTree(points).query(q)
    return q, paint.ravel()[near], f.astype(int)


def bank(b, v):
    """The landing's front and slope as one surface. b runs up the front, over the edge at 0 and on down the slope."""
    ahead = 1 / np.hypot(1, GRADE)
    s = WING + ahead * np.maximum(b, 0.0)
    edge = walk(WING, v)
    y = np.where(b > 0, walk(s, v), edge + b)
    # Break the edge, as F's corners are.
    k = np.clip((b / BREAK + 1) / 2, 0, 1)
    s = np.where(k < 1, WING + k**2 * BREAK * ahead, s)
    y = np.where((k > 0) & (k < 1), edge - (1 - k) ** 2 * BREAK - k**2 * BREAK * ahead * GRADE, y)
    # Beside the deck the map stops a body well short of WING. Where the front is under knee height only the edge
    # of the map's slope does, at s 9.76, so the stones there stand back to it or they reach into the walker's legs.
    back = SLIDE * smooth(*LOW_ENDS, np.abs(v)) * (1 - smooth(0.0, 0.6, b))
    return np.stack([s + back, y - GRADE * back, v], axis=-1)


def fan(v):
    """Where the worn stones of the river end take over from the landing's rubble."""
    return LENGTH - TUCK - 0.42 * smooth(1.05, 2.3, abs(v))


def wing(wall, p, c, f, side):
    """The landing beside the low end. F's wall between ring and bank is the same three-cornered shape, laid on its side."""
    f = f[((p[:, 2] > 0.0) & (p[:, 1] < -0.2) & (p[:, 1] > np.interp(p[:, 0], *np.array(F_BACK).T, left=-99, right=-99)))[f].all(axis=1)]
    across = lambda x: (x + 8.3 if side > 0 else 6.8 - x) * SCALE
    for fold in np.linspace(-BREAK, BREAK, 5):
        p, c, f = cut(p, c, f, across(p[:, 0]) - fold)
    x, y, z = p.T
    b, v = across(x), 1.0 - (y + 1.05) * SCALE
    base, step = bank(b, v), 1e-3
    out = common.unit(np.cross(bank(b, v + step) - base, bank(b + step, v) - base))
    out *= np.sign(out @ [-0.2, 1.0, 0.1])[:, None]
    lift = SCALE * (z - wall.plane(x, y))
    slope = smooth(-0.35, 0.05, b)
    lift = np.clip(lift, -0.13, 0.10) * (1 - slope) + np.clip(0.8 * lift, -0.060, 0.035) * slope
    q = base + out * lift[:, None]
    # Tucked under the coping, and under the worn stones at the foot.
    q[:, 1] -= (0.16 * (1 - smooth(0.86, 1.0, v)) + 0.09 * smooth(0.06, 0.14, q[:, 0] - fan(v))) * slope
    q[:, 2] *= side
    return q, c, f[(q[f, 1].max(axis=1) > 1.30) & (q[f, 0].min(axis=1) < LENGTH)]


def sill(wall, near, far, half, at):
    """Worn stones over the landing past an end of the deck. half(s) is where they stop and turn down."""
    t, u = np.meshgrid(np.linspace(0, 1, 36), np.linspace(-1, 1, 88), indexing="ij")
    v = u * half(near + (far - near) * t)
    start = near if far < near else fan(v)
    s = start + (far - start) * t
    lift, paint = wall(at + v / SCALE, -3.6 - abs(s - near) / SCALE)
    out = abs(s - start)
    y = walk(s, v) + FLUSH - 0.06 * (1 - smooth(0.0, TUCK, out)) - 0.4 * np.maximum(abs(u) - 0.95, 0.0) / 0.05
    lift = np.clip(0.35 * lift, -0.030, 0.025) * smooth(TUCK, 0.5, out)  # comes out smooth, so the seam stays straight
    return drape(np.stack([s, y, v], axis=-1), lift, paint, 2400, np.array([0, 1.0, 0]))


# --- paint and write ---------------------------------------------------------


def write(output, shells):
    common.groups.clear()
    shear = np.array([[1, -GRADE, 0], [0, 1, 0], [0, 0, 1.0]])
    for kind, (p, c, f) in shells:
        used, ids = np.unique(f, return_inverse=True)
        p, c, f = p[used], c[used], ids.reshape(-1, 3)
        cross = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
        n = np.zeros_like(p)
        for i in range(3):
            np.add.at(n, f[:, i], cross)
        n = fit.norm(n)
        n[np.linalg.norm(n, axis=1) < 0.9] = [0, 1, 0]
        s, y, v = p.T
        below = deck(s) - y
        # The same washes as fit.py, laid again for A's depth.
        c = c - 0.14 * smooth(0.4, 4.0, below) - 0.15 * smooth(0.1, 0.8, -n[:, 1])
        c -= 0.06 * (1 - smooth(0.5, 1.64, np.abs(v))) * smooth(0.0, 1.0, below)
        c = np.clip(c, 0.20, 1.0)
        uv = np.c_[s - LENGTH / 2 + 0.5 * v, y - 5.3 + 0.91 * v] / [3.4, 4.5]
        # What the path runs over takes the path's paint. The rest is granite, as at B and F.
        paved = (n[f, 1].mean(axis=1) > 0.38) & ((kind == "sill") | (below[f].mean(axis=1) < 0.07)) & (kind != "wing")
        model = np.c_[s - LENGTH / 2, y - deck(s), v]
        for name, mask in (("Arch", ~paved), ("Deck", paved)):
            if mask.any():
                used, ids = np.unique(f[mask], return_inverse=True)
                common.push(name, "Granite", model[used], uv[used], np.c_[c, c, c][used], ids.reshape(-1, 3), (n @ shear.T)[used])
    common.write(output / "a.glb", True, scene="Hongye", generator="Saejae / fitted ramp arch", palette=["Granite"])


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    points, normals, paint, faces = quarry(HONGYE / "f.glb")
    wall = Wall(points, normals, paint)
    shells = [("span", span(points, paint, faces))]
    shells += [("wing", wing(wall, points, paint, faces, side)) for side in (1, -1)]
    shells += [("sill", sill(wall, TUCK, -0.62, lambda s: 1.06 + np.maximum(-s, 0.0), -7.6))]
    shells += [("sill", sill(wall, LENGTH, LENGTH + 0.85, lambda s: np.full_like(s, 2.5), 6.9))]
    args.output.mkdir(parents=True, exist_ok=True)
    write(args.output, shells)
