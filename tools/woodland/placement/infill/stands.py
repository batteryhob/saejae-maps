"""성목. 축소된 것을 온전한 크기로 다시 세우고, 보이는 빈 자리와 폭포·물가에 새 무리를 고른다."""
import json
import math
from pathlib import Path

import numpy as np
from scipy import ndimage as ndi

from ledger import wild
from terrain import BRINK, CLIFF, KEEP, PATH, SLIM, SPECIES, TREE, WATER, Spots, smooth, tree_gap

GROWN = 5.  # 교목으로 치는 가장 낮은 키(FAO FRA의 나무 기준). 화면에 선 키로 잰다
SHRUNK = .72  # 모델 키의 이만큼도 안 되면 타고난 크기 차이가 아니라 줄인 것이다
FULL = (.86, 1.08)  # 새로 세우는 배율. 모델 그대로의 앞뒤 한 뼘이다
LEAST = .80  # 규칙에 걸려 줄이더라도 여기까지다
ROOM = 5.95  # Land가 재어 주는 가장 큰 수관
FACE = .8  # 폭포가 보이던 시점마다 새 나무가 선 뒤에도 보여야 하는 물줄기의 몫


def least(m, a, b):
    """두 밑동의 최소 간격. 같은 수종·수형이 나란히 서지 않게 한다."""
    if a == b:
        return 9. if m >= "g" else 5.4
    return 2.8 if m >= "g" else 2.45


def route_eyes(land, step=10., brook=False):
    """걷는 길(brook이면 물길)을 따라 놓은 카메라 높이의 시점. [x, z, y]"""
    out = []
    for floor in land.info["floors"]:
        if (floor["kind"] == "stream") != brook:
            continue
        pts = floor["pts"] or [[p[0], 0, p[1]] for p in floor["poly"][:1]]
        for a, b in zip(pts, pts[1:]):
            n = max(1, round(math.dist(a[::2][:2], b[::2][:2]) / step))
            out += [(a[0] + (b[0] - a[0]) * k / n, a[2] + (b[2] - a[2]) * k / n) for k in range(n)]
    p = np.array(out).reshape(-1, 2)
    return np.c_[p, land.height(p[:, 0], p[:, 1]) + 2.3]


def seen(land, eyes, x, z, up=5., reach=230.):
    """걷는 길의 시점 가운데 이 자리 나무의 위쪽이 보이는 수."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    y = land.height(x, z) + up
    total = np.zeros(len(x), int)
    t = np.linspace(.04, .97, 44)[:, None]
    for ex, ez, ey in eyes:
        pick = np.flatnonzero(np.hypot(x - ex, z - ez) < reach)
        if not len(pick):
            continue
        px, pz, py = ex + (x[pick] - ex) * t, ez + (z[pick] - ez) * t, ey + (y[pick] - ey) * t
        ground = ndi.map_coordinates(land.y, [pz - land.z0 - .5, px - land.x0 - .5], order=1, mode="nearest")
        total[pick] += (ground < py).all(0)
    return total


def spared(m, land):
    """refit/keep.json의 발판 둘레와 시선. Land.bars가 세지 않는 카메라와 낮은 줄기의 틈이라 새 나무도 비켜 선다."""
    keep = json.loads((Path(__file__).resolve().parents[1] / "refit/keep.json").read_text())
    out = np.zeros(land.y.shape, bool)
    for spot in keep["watch"].get(m, []):
        out |= np.hypot(land.X - spot["at"][0], land.Z - spot["at"][1]) < spot["stand"] + spot["clear"] + 2
    for pair in keep["sight"].get(m, []):
        gx, gy, gz = pair["goal"]
        for ex, ey, ez in pair["eyes"]:
            dx, dz = gx - ex, gz - ez
            t = np.clip(((land.X - ex) * dx + (land.Z - ez) * dz) / (dx * dx + dz * dz), 0, 1)
            up = ey + (gy - ey) * t - land.y
            out |= (np.hypot(land.X - ex - dx * t, land.Z - ez - dz * t) < ROOM) & (up > -1) & (up < 12)
    return out


class Falls:
    """폭포마다 산길(400 m까지), 물길(110 m까지), 관찰 지점에서 물줄기의 다섯 높이를 보는 시선. 어느 시점에서도 보이던 높이의 4/5는 남긴다."""

    def __init__(self, land, trees, dims):
        self.land, self.views = land, []
        trail, brook = route_eyes(land, 4.), route_eyes(land, 6., True)
        spots = np.array([(b["pos"][0], b["pos"][2], b["pos"][1] + 2.3) for b in land.info["beats"]]).reshape(-1, 3)
        t = np.linspace(.02, 1, 90)[:, None]
        for x, z in land.falls:
            face = land.y[np.hypot(land.X - x, land.Z - z) < 7]
            goal = face.min() + np.array([.1, .3, .5, .7, .9]) * np.ptp(face)
            away = lambda e: np.hypot(e[:, 0] - x, e[:, 1] - z)
            watch = spots[(away(spots) > 9) & (away(spots) < 400)]
            back = (watch[:, :2] - (x, z)) / away(watch)[:, None] * 4.5  # 관찰 지점에서 폭포를 볼 때의 카메라
            watch = np.r_[watch, np.c_[watch[:, :2] + back, watch[:, 2]]]
            eyes = np.r_[watch, trail[(away(trail) > 9) & (away(trail) < 400)], brook[(away(brook) > 9) & (away(brook) < 110)]]
            near = t * (1 - 8 / np.maximum(away(eyes), 9))
            px, pz = eyes[:, 0] + (x - eyes[:, 0]) * near, eyes[:, 1] + (z - eyes[:, 1]) * near
            ground = ndi.map_coordinates(land.y, [pz - land.z0 - .5, px - land.x0 - .5], order=1, mode="nearest")
            clear = np.array([(ground < eyes[:, 2] + (y - eyes[:, 2]) * near).all(0) for y in goal]).T
            seen = clear.sum(1) >= 2
            if seen.any():
                self.views.append(dict(at=(x, z), goal=goal, eyes=eyes[seen], open=clear[seen], shut=np.zeros((int(seen.sum()), 5), int), need=2))
        for tree in trees:
            r, h = dims[tree["kind"], tree["variant"]]
            self.stand(tree["x"], tree["z"], r * tree["wide"], h * tree["tall"])
        for v in self.views:
            v["first"] = self.sees(v, v["shut"] == 0)
            v["need"] = np.maximum(2, np.ceil(FACE * (v["open"] & (v["shut"] == 0)).sum(1)))

    @staticmethod
    def sees(v, free):
        """폭포가 보이는 시점. 처음에는 물줄기의 다섯 높이 가운데 둘, 나무를 세울 때는 처음 보이던 높이의 4/5가 트여야 한다."""
        return (v["open"] & free).sum(1) >= v["need"]

    def _cross(self, v, x, z, r, h):
        """이 수관이 막는 시선과, 물줄기까지의 거리에 견준 자리."""
        y = float(self.land.height(x, z)[0])
        dx, dz = v["at"][0] - v["eyes"][:, 0], v["at"][1] - v["eyes"][:, 1]
        tx, tz, far = x - v["eyes"][:, 0], z - v["eyes"][:, 1], np.hypot(dx, dz)
        ahead, side = (tx * dx + tz * dz) / far, np.abs(tx * dz - tz * dx) / far
        up = v["eyes"][:, 2:] + (v["goal"] - v["eyes"][:, 2:]) * (ahead / far)[:, None] - y
        over = (side < .7 * r + ahead / far) & (ahead > 1) & (ahead < far)
        return over[:, None] & (up > .15 * h) & (up < .97 * h), far, ahead, side

    def stand(self, x, z, r, h, sign=1):
        for v in self.views:
            v["shut"] += sign * self._cross(v, x, z, r, h)[0]

    def hides(self, x, z, r, h):
        """이 나무가 서면 폭포를 가리는 시점이 생기는가."""
        return any((v["first"] & ~self.sees(v, (v["shut"] == 0) & ~self._cross(v, x, z, r, h)[0])).any() for v in self.views)

    def frames(self, x, z, r, h):
        """110 m 안의 시점 가운데, 폭포를 막지 않고 물줄기 옆 26도 안에 이 나무가 서는 몫."""
        best = 0.
        for v in self.views:
            over, far, ahead, side = self._cross(v, x, z, r, h)
            use = far < 110
            if use.any():
                best = max(best, float((~over.any(1) & (side < .49 * ahead) & (np.hypot(ahead, side) < far + 8))[use].mean()))
        return best

    def lost(self):
        """폭포마다 [처음 보이던 시점, 지금 가려진 시점]."""
        return [[int(v["first"].sum()), int((v["first"] & ~self.sees(v, v["shut"] == 0)).sum())] for v in self.views]


def patch(x, z):
    """무리와 빈터가 갈리는 결. 60 m 안팎의 느린 물결 둘에 잔물결 하나를 얹는다."""
    return np.sin(.087 * x + .048 * z) + .75 * np.sin(.113 * z - .051 * x + 1.1) + .43 * np.cos(.238 * x - .082 * z)


def species(m, rng, slope, shore, high, shade):
    v = rng.random()
    if m <= "c":
        # 소나무는 마른 등성이와 비탈, 자작은 누운 자리의 무리
        return "pine" if v < (.74 if slope > .46 or high else .42) else "birch"
    if m in "ef":
        if shore < 12 and slope < .5:
            return "cherry" if v < .38 else ("zelkova" if v < .66 else ("oak" if v < .84 else "pine"))
        if slope > .48 or high:
            return "pine" if v < .66 else ("cherry" if v < .82 else "oak")
        return "cherry" if v < .27 else ("oak" if v < .53 else ("zelkova" if v < .76 else "pine"))
    if m == "d":
        if shore < 9 and slope < .45:
            return "willow" if v < .22 else ("cherry" if v < .50 else ("hornbeam" if v < .80 else "pine"))
        if slope > .48 or high:
            return "pine" if v < .68 else ("cherry" if v < .82 else "oak")
        return "cherry" if v < .22 else ("oak" if v < .44 else ("hornbeam" if v < .70 else ("zelkova" if v < .82 else "pine")))
    if shore < 9 and slope < .45:
        return "willow" if v < .44 else ("hornbeam" if v < .72 else ("zelkova" if v < .88 else "pine"))
    if slope > .48 or high:
        return "pine" if v < .70 else ("oak" if v < .90 else "hornbeam")
    if shade > .5:
        return "hornbeam" if v < .52 else ("oak" if v < .80 else "pine")
    return "oak" if v < .38 else ("zelkova" if v < .62 else ("pine" if v < .84 else "hornbeam"))


def options(m, rng, kind, dims, used=()):
    """이 자리에 세워 볼 수형과 크기 셋. 가까운 같은 수형은 뒤로 미룬다."""
    out = []
    order = sorted(range(3), key=lambda v: ((kind, v) in used, rng.random()))
    for v in order:
        r, h = dims[kind, v]
        top = min(ROOM / r, FULL[1])
        scale = min(top, rng.uniform(*FULL))
        out.append((kind, v, round(scale, 3), round(rng.uniform(0, math.tau), 4), r * scale, h * scale))
        small = max(LEAST, scale * .88)
        if small < scale - .03:
            out.append((kind, v, round(small, 3), out[-1][3], r * small, h * small))
    return out


def shrunken(tree, dims):
    """성목 모델을 줄여 관목 키로 세운 것. 5 m보다 낮으면서 모델의 7할이 안 되는 나무만이다.
    그보다 큰 나무의 크기 차이와, 비탈에 맞추느라 좁아진 폭은 건드리지 않는다."""
    return tree["tall"] < SHRUNK and tree["tall"] * dims[tree["kind"], tree["variant"]][1] < GROWN


def repair_jobs(m, land, trees, dims, rng):
    """축소 성목마다 온전한 크기로 세워 볼 후보. 제자리가 먼저이고, 안 되면 14 m 안의 가까운 자리부터 본다."""
    fits = ((land.bits & (TREE | SLIM)) > 0) & ((land.bits & (PATH | WATER | CLIFF | BRINK | KEEP)) == 0) & (land.edge >= 1.2) & ~land.busy & ~land.brush
    j, i = np.nonzero(fits)
    cells = tree_gap(np.c_[land.x0 + i + .5, land.z0 + j + .5])
    out = []
    for t in trees:
        if not shrunken(t, dims) or t["fixed"]:
            continue
        spots = [(t["x"] + .02, t["z"] + .02)]
        near = [n for n in cells.query_ball_point((t["x"], t["z"]), 14.)]
        near.sort(key=lambda n: math.dist(cells.data[n], (t["x"], t["z"])))
        for n in near[::max(1, len(near) // 14)][:14]:
            spots.append(tuple(cells.data[n] + rng.uniform(-.45, .45, 2)))
        for n, (x, z) in enumerate(spots):
            shapes = options(m, rng, t["kind"], dims)
            out.append((t, x, z, shapes if n == 0 else shapes[:3]))
    return out


def candidates(m, land, adults, stones, dims, falls, rng):
    """새 성목의 후보. (중요도, x, z, 간격, [수형 후보])"""
    fits = (land.bits & (TREE | SLIM)) > 0
    fits &= (land.bits & (PATH | WATER | CLIFF | BRINK | KEEP)) == 0
    fits &= (land.slope < .70) & (land.edge >= 1.6) & ~land.busy & ~land.brush
    j, i = np.nonzero(fits)
    x = land.x0 + i + rng.random(len(i))
    z = land.z0 + j + rng.random(len(i))
    tree = tree_gap([(t["x"], t["z"]) for t in adults])
    gap = tree.query(np.c_[x, z])[0]
    keep = gap >= 3.6
    x, z, gap, j, i = x[keep], z[keep], gap[keep], j[keep], i[keep]
    view = seen(land, route_eyes(land), x, z)
    fall = np.min([np.hypot(x - a, z - b) for a, b in land.falls], axis=0) if land.falls else np.full(len(x), 999.)
    crowd = np.array([len(c) for c in tree.query_ball_point(np.c_[x, z], 30)])
    wave = patch(x, z)
    shore, slope, route = land.shore[j, i], land.slope[j, i], land.route[j, i]
    # 폭포 둘레와 물가는 촘촘한 무리, 한적한 관찰 자리는 중간, 나머지는 무리와 빈터를 번갈아 둔다.
    want = np.where(wave > .25, 5.0, np.where(wave > -.5, 6.4, 8.6))
    want = np.where(crowd <= 8, np.minimum(want, 5.2), want)
    want = np.where(shore < 13, np.minimum(want, 4.9), want)
    want = np.where(fall < 62, np.minimum(want, 4.3), want)
    near = smooth(120, 12, route)
    rank = 2.2 * (fall < 62) + 1.1 * (shore < 13) + 1.0 * (crowd <= 8) + .9 * near + 1.3 * smooth(0, 26, view) + .5 * smooth(4, 14, gap) + .35 * rng.random(len(x))
    use = (view >= 2) & (gap >= want * .86)
    # 걸어 들어갈 때 물줄기 옆을 받치는 자리를 먼저 세운다. 가리는지는 settle이 실제 수관으로 본다.
    for n in np.flatnonzero(use & (fall < 110)):
        rank[n] += 1.6 * falls.frames(x[n], z[n], 4.6, 9.4)
    # 바위턱과 능선 끝에는 소나무가 먼저 선다.
    high = (land.y - ndi.minimum_filter(land.y, 9))[j, i] > 4.5
    shade = land.shelter[j, i]
    out = []
    for n in np.flatnonzero(use)[np.argsort(-rank[use], kind="stable")]:
        kind = species(m, rng, slope[n], shore[n], high[n], shade[n])
        if m == "d" and kind == "oak" and wild(x[n], z[n]) > .77:
            kind = "cherry"
        extra = "pine" if kind != "pine" else ("cherry" if m in "def" else ("oak" if m > "f" else "birch"))
        shapes = options(m, rng, kind, dims) + options(m, rng, extra, dims)[:2]
        out.append((float(rank[n]), float(x[n]), float(z[n]), float(want[n] * rng.uniform(.9, 1.18)), shapes))
    return out


def clear_of_stones(stones, x, z, scale):
    return all(d >= r + 1.1 * scale for d, (_, _, r, _) in stones.near(x, z, 5.))


def settle(m, rows, stems, stones, passed, stood, falls):
    """rows 차례대로 규칙을 통과한 첫 수형을 세운다. stems에는 서 있는 나무가 들어 있고 세운 나무를 보탠다."""
    out = []
    for n, (x, z, want, shapes, extra) in enumerate(rows):
        if extra.get("one") in stood:
            continue
        near = [(d, row[3]) for d, row in stems.near(x, z, 9.)]
        if near and min(d for d, _ in near) < want:
            continue
        for k, (kind, v, scale, angle, r, h) in enumerate(shapes):
            if not passed[n][k] or any(d < least(m, (kind, v), tag) for d, tag in near) or not clear_of_stones(stones, x, z, scale) or falls.hides(x, z, r, h):
                continue
            pick = dict(kind=kind, variant=v, x=round(x, 3), z=round(z, 3), scale=scale, angle=angle, r=r, h=h, **extra)
            stems.add(pick["x"], pick["z"], 0., (kind, v))
            falls.stand(pick["x"], pick["z"], r, h)
            out.append(pick)
            if "one" in extra:
                stood.add(extra["one"])
            break
    return out
