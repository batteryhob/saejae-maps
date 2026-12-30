"""낮은 식생. 실행 중의 풀이 서지 않는 가파른 풀빛 사면과 벽 발치를 덮고, 물가와 숲 가장자리에 꽃무리를 놓는다."""
import math

import numpy as np
from scipy import ndimage as ndi

from stands import route_eyes, seen
from terrain import BRINK, KEEP, LOW, PATH, WATER, Spots, smooth

SIGHT = 30.  # 낮은 식생이 그려지는 거리
STEEP = .81  # grove.gd의 _meadow가 풀을 심는 가장 가파른 비탈
THAW = {"a": .56, "b": .68, "c": .80}  # 눈이 남은 맵의 몫. grove.gd의 _meadow가 climate로 풀을 줄이는 비율이다
SIZE = {"grass": (.50, .77), "silver": (.86, 1.45), "azalea": (.70, 1.14), "fern": (.60, .70), "flower": (.32, .66), "yellow": (.40, .36),
        "daylily": (.55, .82), "hosta": (.40, .68), "rockfern": (.20, .22), "clubmat": (.32, .13)}
SCALE = {"grass": (.72, 1.12), "silver": (.62, 1.0), "azalea": (.74, 1.16), "fern": (.74, 1.16), "flower": (.72, 1.08), "yellow": (.75, 1.1),
         "daylily": (.78, 1.14), "hosta": (.78, 1.14), "rockfern": (.85, 1.3), "clubmat": (.85, 1.3)}


def drift(x, z):
    """꽃과 고사리의 무리. 실행 중의 풀이 쓰는 결과 같은 크기의 물결이라 서로 이어진다."""
    return np.sin(.45 * x + .24 * z) + .77 * np.sin(.75 * z - .27 * x)


def tide(x, z):
    return np.sin(.137 * x + .094 * z) + .71 * np.sin(.121 * z - .083 * x + 1.7)


def kind_of(m, rng, x, z, slope, shade, shore, place):
    """맵과 자리에 맞는 종. place는 slope(가파른 사면), foot(벽 발치), lawn(D의 길섶), bank(물가), under(나무 밑), bed(꽃무리)."""
    d, v = drift(x, z), rng.random()
    if m <= "b":
        return "silver" if (d > .35 and v < .62) or v < .10 else "grass"
    if m == "c":
        if d > .55 and slope < .95 and v < .52:
            return "azalea"
        return "silver" if d < -.55 and v < .60 else "grass"
    if m in "def":
        if place == "lawn":
            return "grass" if v < .74 else ("flower" if d > -.2 else ("yellow" if v < .84 else "grass"))
        if place == "bank":
            return "grass" if v < .46 else ("fern" if v < .74 else ("azalea" if v < .86 and d > 0 else "flower"))
        if place == "under":
            return "fern" if v < (.62 if shade > .4 else .34) else ("flower" if v < .66 else ("azalea" if v < .80 else "grass"))
        if shade > .55:
            return "fern" if v < .58 else ("azalea" if v < .72 and d > .2 else "grass")
        if d > .50:
            return "azalea" if v < .62 else ("flower" if v < .80 else "grass")
        if d < -.75 and slope < .9:
            return "yellow" if v < .40 and m == "f" else ("flower" if v < .66 else "grass")
        return "grass" if v < .74 else ("fern" if v < .88 else "flower")
    moist = shore < 7
    if place == "bank":
        return "grass" if v < .42 else ("hosta" if v < .62 and shade > .25 else ("fern" if v < .84 else "flower"))
    if place == "under":
        return "fern" if v < .46 else ("hosta" if v < .66 and slope < .5 else ("clubmat" if v < .76 and slope < .4 else "grass"))
    if shade > .50 or moist:
        return "fern" if v < (.62 if d > -.2 else .36) else ("rockfern" if v < .72 and slope > .7 else ("hosta" if v < .80 and slope < .6 else "grass"))
    if d > .62:
        return "daylily" if v < .46 else ("flower" if v < .70 else "grass")
    return "grass" if v < .80 else ("fern" if v < .92 else "flower")


class Sward:
    def __init__(self, m, land, stones, stems, rng):
        self.m, self.land, self.rng, self.share = m, land, rng, THAW.get(m, 1.)
        self.stones, self.stems = stones, stems
        self.taken = Spots()
        self.rows = []
        bits = land.bits
        self.open = ((bits & LOW) > 0) & ((bits & (PATH | WATER | BRINK | KEEP)) == 0) & ~land.busy & (land.route <= SIGHT)
        # 붙고 떨어지는 발치 5 m, 벽 머리 2.2 m, 벽으로 드는 길에서 3 m는 그대로 비운다. land.front는 이름과 달리 벽선의 뒤쪽이다.
        by = land.wall < 12
        self.open &= ~by | np.where(land.front, (land.wall >= 2.2) & (land.edge >= 3.), (land.wall >= 5.) & (land.edge >= 3.))
        # 길에서 보이지 않는 뒷면은 심지 않는다. 가까운 비탈은 다 덮고 멀수록 성기게 한다.
        self.eyes = route_eyes(land)
        j, i = np.nonzero(self.open)
        hits = seen(land, self.eyes, land.X[j, i], land.Z[j, i], .5, SIGHT + 2)
        self.near = np.zeros(land.y.shape, np.float32)
        self.near[j, i] = np.where(hits > 0, 1. - .80 * smooth(7., SIGHT, land.route[j, i]), 0.)
        self.near = ndi.maximum_filter(self.near, 3) * self.open
        self.open &= self.near > 0
        self.band = by & land.front & (land.shut > .5)  # 실행 중의 풀이 비우는 벽 머리 쪽 띠. 뜻은 발치였으나 land.front의 방향이 반대다

    def cell(self, field, x, z):
        j, i = self.land.cell(x, z)
        return field[j, i]

    def free(self, kind, x, z, scale, gap):
        r = SIZE[kind][0] * scale
        if any(d < gap for d, _ in self.taken.near(x, z, gap)):
            return False
        if any(d < 1.02 * s + .55 * r + .06 for d, (_, _, s, _) in self.stones.near(x, z, 5.)):
            return False
        return all(d > .62 for d, _ in self.stems.near(x, z, 1.2))

    def put(self, kind, x, z, place, big=1.):
        low, high = SCALE[kind]
        scale = round(self.rng.uniform(low, high) * float(big), 3)
        level = 1  # 실행 중의 풀과 같은 그물이고 가까이에서도 가볍다
        self.taken.add(x, z, SIZE[kind][0] * scale, kind)
        self.rows.append([f"{kind}_{level}_{self.rng.integers(3)}", round(x, 3), round(z, 3), scale, round(self.rng.uniform(0, math.tau), 4), place])

    def cover(self, mask, place, gap, share=1.):
        """mask 칸을 고르지 않은 간격으로 덮는다. 길가가 가장 촘촘하고, 결이 낮은 곳은 성기게 두어 붓자국이 비친다."""
        land, rng = self.land, self.rng
        j, i = np.nonzero(mask & self.open)
        if not len(j):
            return 0
        pick = rng.permutation(np.repeat(np.arange(len(j)), 5))
        x = land.x0 + i[pick] + rng.random(len(pick))
        z = land.z0 + j[pick] + rng.random(len(pick))
        wave = smooth(-1.2, 1.1, tide(x, z) + .45 * drift(x, z))
        before = len(self.rows)
        for a, b, w, jj, ii in zip(x, z, wave, j[pick], i[pick]):
            if rng.random() > self.share * share * (.50 + .50 * w) * self.near[jj, ii]:
                continue
            slope, shade, shore = land.slope[jj, ii], land.shelter[jj, ii], land.shore[jj, ii]
            kind = kind_of(self.m, rng, a, b, slope, shade, shore, place)
            if kind == "clubmat" and slope > .5:
                kind = "grass"
            space = gap * (1.4 - .4 * w) * (2.3 - 1.3 * self.near[jj, ii]) * (1.3 if kind in ("silver", "azalea") else 1.)
            low = rng.uniform(*SCALE[kind])
            if not self.free(kind, a, b, low, space):
                continue
            self.put(kind, a, b, place, .6 + .4 * smooth(.4, 3.5, land.edge[jj, ii]) if place == "lawn" else 1.)
        return len(self.rows) - before

    def beds(self, count, reach, kinds, near, spread=15.):
        """길에서 보이는 자리에 등고선을 따라 길쭉한 꽃무리를 놓는다. near는 중심이 될 칸이다."""
        land, rng = self.land, self.rng
        j, i = np.nonzero(near & self.open & (land.slope < .72))
        centres, before, count = [], len(self.rows), count * self.share
        for n in rng.permutation(len(j)):
            if len(centres) >= count:
                break
            x, z = land.x0 + i[n] + .5, land.z0 + j[n] + .5
            if any(math.dist((x, z), c) < spread for c in centres):
                continue
            gx, gz = land.gx[j[n], i[n]], land.gz[j[n], i[n]]
            along = math.atan2(gx, -gz) if math.hypot(gx, gz) > .08 else rng.uniform(0, math.tau)
            length, width = rng.uniform(*reach), rng.uniform(.9, 1.9)
            kind = kinds[rng.integers(len(kinds))]
            made = 0
            for _ in range(int(length * width * 5)):
                u, v = rng.normal(0, .46) * length, rng.normal(0, .46) * width
                v += .9 * math.sin(u * .7 + n)
                a, b = x + u * math.cos(along) - v * math.sin(along), z + u * math.sin(along) + v * math.cos(along)
                if not (land.x0 + 2 < a < land.x0 + land.nx - 2 and land.z0 + 2 < b < land.z0 + land.nz - 2) or not self.cell(self.open, a, b):
                    continue
                k = kind if rng.random() < .80 else kind_of(self.m, rng, a, b, self.cell(land.slope, a, b), self.cell(land.shelter, a, b), self.cell(land.shore, a, b), "bed")
                if not self.free(k, a, b, 1., .46 + .30 * SIZE[k][0]):
                    continue
                self.put(k, a, b, "bed")
                made += 1
            if made:
                centres.append((x, z))
        return len(self.rows) - before

    def skirts(self, trees):
        """새로 선 성목의 밑동 둘레. 뿌리목은 비우고 그늘 쪽으로 몰아 심는다."""
        before = len(self.rows)
        for t in trees:
            lean = self.rng.uniform(0, math.tau)
            for _ in range(int(self.rng.integers(5, 11))):
                a = lean + self.rng.normal(0, 1.15)
                d = self.rng.uniform(.95, 2.7) * t["scale"]
                x, z = t["x"] + math.cos(a) * d, t["z"] + math.sin(a) * d
                if not self.cell(self.open, x, z) or self.cell(self.land.slope, x, z) > 1.1:
                    continue
                kind = kind_of(self.m, self.rng, x, z, self.cell(self.land.slope, x, z), max(.45, self.cell(self.land.shelter, x, z)), self.cell(self.land.shore, x, z), "under")
                if self.free(kind, x, z, 1., .52):
                    self.put(kind, x, z, "under")
        return len(self.rows) - before


def plan(m, land, stones, stems, new, rng):
    s = Sward(m, land, stones, stems, rng)
    count = {}
    green = (land.paint > .5) & (land.slope < 1.17)
    if m == "d":
        # field.gd의 풀은 52도까지 난다. 서식 지도가 막은 누운 땅과 길섶만 덮고, 폭포 마당은 fall/foot.gd의 몫으로 둔다.
        yard = (land.X > -45) & (land.X < 70) & (land.Z > -160) & (land.Z < -98)
        s.open &= ~yard
        count["lawn"] = s.cover(green & (land.shut > .5), "lawn", .72)
    else:
        count["slope"] = s.cover(green & (land.slope > STEEP - .03) & ~s.band, "slope", .60)
        count["foot"] = s.cover(green & s.band, "foot", .70)
    if land.falls or (land.shore < 90).any():
        wet = (land.shore > .5) & (land.shore < 5.) & (land.edge > 2.6) & (land.slope < 1.)
        close = np.min([np.hypot(land.X - a, land.Z - b) for a, b in land.falls], axis=0) < 62 if land.falls else np.zeros(land.y.shape, bool)
        count["bank"] = s.cover(wet & close, "bank", 1.05) + s.cover(wet & ~close, "bank", 1.7, .5)
    count["under"] = s.skirts(new)
    # 원화 9: 절벽이 땅과 만나는 줄과 숲 가장자리에 꽃이 몰리고, 볕 드는 누운 풀밭에는 드문드문 이어진다.
    cliff = ndi.distance_transform_edt(land.slope < 1.35)
    foot = (cliff > 1.) & (cliff < 5.) & (land.edge > 1.4) & (land.route < 18)
    side = (land.edge > 1.6) & (land.edge < 9.) & (land.slope < .6)
    walk = 10 * len(s.eyes)  # 걷는 길의 길이
    kinds = {"a": ["silver", "grass"], "b": ["silver", "grass"], "c": ["azalea", "azalea", "silver"], "d": ["azalea", "flower", "yellow", "flower"],
             "e": ["azalea", "flower", "flower", "fern"], "f": ["azalea", "azalea", "flower", "yellow"]}.get(m, ["daylily", "flower", "daylily", "hosta"])
    count["bed"] = s.beds(walk // 34, (2.6, 5.4), kinds, foot) + s.beds(walk // 55, (2.2, 4.6), kinds, side, 22.)
    return s.rows, count
