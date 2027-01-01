"""나무 수형을 짓는 연장.

골격(Habit)은 수형마다 한 번만 짓는다. 줄기와 가지의 마디, 수관의 중심, 늘어진 가지, 뿌리가 여기 든다. 세 거리의 그물(Skin)은
모두 그 골격에서 뽑으므로 거리가 바뀌어도 큰 갈림과 수관이 제자리에 있다.

가지는 반드시 부모의 속심에서 시작하고, 부모의 겉을 뚫고 나오는 데가 조금 부푼다. 드러난 끝은 모두 막는다.
길이는 m, 각은 도(度)다. 물감이 읽는 점의 색과 UV는 기존 나무의 것과 같은 뜻이다.
"""
import math
import struct
import sys
from pathlib import Path
from random import Random

import numpy as np

sys.path.append(str(Path(__file__).resolve().parent.parent / "trees"))  # check.py는 여기 것이 먼저다
import hold  # noqa: E402

X, Y, Z = np.eye(3)
TAU = math.tau
SOIL = 0.10  # 평지에 선 그물에서 땅의 높이. rooting.gdshaderinc의 ROOT_SOIL

# 수종마다 줄기와 잎의 물감, 줄기 색의 첫 칸(물감이 수종을 가리는 값)
BARK = {"pine": ("bark", 0.79), "oak": ("bark", 0.26), "cherry": ("bark", 0.365), "maple": ("bark", 0.55), "gold": ("bark", 0.285),
        "zelkova": ("gorge_bark", 0.13), "hornbeam": ("gorge_bark", 0.495), "willow": ("gorge_bark", 0.859), "birch": ("birch_bark", 0.0)}
LEAF = {"gold": "ginkgo"}
GORGE = {"zelkova": 0.057, "hornbeam": 0.145, "willow": 0.084}  # 골진 수피의 깊이
TIP = {"birch": 0.011, "gold": 0.013} | dict.fromkeys(("pine", "oak", "cherry", "maple", "zelkova", "hornbeam", "willow"), 0.016)  # 잎 뭉치를 든 마디의 가장 가는 반지름
# 잎 그림판에서 한 가지가 차지하는 칸: 왼쪽, 위, 오른쪽, 아래, 가지 밑의 가로 자리
SPRAY = {"pine": (0, 0, 629, 600, 303, 1254, 1254), "cherry": (638, 0, 1253, 598, 935, 1254, 1254),
         "maple": (0, 610, 630, 1253, 312, 1254, 1254), "oak": (0, 629, 624, 1246, 303, 1254, 1254),
         "birch": (0, 629, 624, 1246, 303, 1254, 1254)}


def vec(*p):
    return np.array(p, dtype=np.float64)


def unit(v):
    return v / max(1e-9, math.sqrt(float(v @ v)))


def ray(az):
    """방위각 az(라디안)로 뻗는 수평 방향."""
    return vec(math.cos(az), 0.0, math.sin(az))


def clamp(v, low=0.0, high=1.0):
    return min(max(float(v), low), high)


def hermite(a, b, da, db, t):
    d = math.sqrt(float((b - a) @ (b - a)))
    return (a * (1 - t) ** 2 * (1 + 2 * t) + b * t * t * (3 - 2 * t)
            + d * (1 - t) * t * (da * (1 - t) - db * t))


class Limb:
    """한 줄로 이어진 줄기나 가지. at은 마디, r은 마디의 반지름이다."""

    def __init__(self, at, r, role, parent=None, knot=0):
        self.at = [np.asarray(p, float) for p in at]
        self.r = [float(v) for v in r]
        assert len(self.at) == len(self.r) >= 2
        self.role, self.parent, self.knot = role, parent, knot
        self.seat = None  # 부모의 속에 묻혀 비스듬히 나오는 굵은 갈래의 첫 고리. 부모의 속심, 겉으로 치우칠 길, 반지름
        self.firm = set()  # 먼 그물에서도 지우지 않는 마디
        self.drawn = True  # 거짓이면 걷은 가지다(prune)

    def way(self, k):
        """마디 k에서 자라는 방향."""
        return unit(self.at[min(k + 1, len(self.at) - 1)] - self.at[max(k - 1, 0)])

    @property
    def tip(self):
        return self.at[-1]

    @property
    def heading(self):
        d = self.at[-1] - self.at[-2]
        return math.atan2(d[2], d[0])


class Habit:
    """수형 하나의 골격."""

    def __init__(self, kind, form, seed):
        self.kind, self.form, self.seed = kind, form, seed
        self.hand = Random(seed).uniform
        self.limbs, self.roots = [], []
        self.crowns = []  # 자리, 크기, 방위, 기울기, 밝기
        self.whips = []   # 자리, 크기, 방위, 길이, 밝기

    # ---- 줄기와 가지 ----------------------------------------------------------

    def stem(self, *rows):
        """마디를 하나씩 적은 줄기. 행은 (x, y, z, 반지름)이다. 첫 줄기가 나무의 몸이다."""
        limb = Limb([r[:3] for r in rows], [r[3] for r in rows], "stem")
        self.limbs.append(limb)
        return limb

    def fork(self, parent, k, *rows, role="stem", r=None):
        """부모의 마디 k에서 갈라져 적은 마디를 지나는 줄기."""
        r = r or parent.r[k] * 0.8
        return self.join(Limb([parent.at[k]] + [q[:3] for q in rows], [r] + [q[3] for q in rows], role, parent, k))

    def join(self, limb):
        """갈래를 부모에 붙인다. 부모만큼 굵은 갈래는 마디보다 아래의 속에서 올라와 능선을 이루며 갈라진다."""
        parent, k, r = limb.parent, limb.knot, limb.r[0]
        core, axis = parent.r[k], parent.way(k)
        assert r < core * 0.97, (self.kind, self.form, "부모보다 굵은 가지", r, core, k)
        way = unit(limb.at[1] - limb.at[0])
        rise = float(way @ axis)
        if r > max(0.42 * core, 0.055) and rise > 0.42:
            out = unit(way - axis * rise)
            limb.seat = (parent.at[k] - axis * 1.55 * core, out * (core - r), 0.90 * r)
            limb.at[0] = parent.at[k] - axis * 0.20 * core + out * 1.0 * (core - r)
        self.limbs.append(limb)
        return limb

    def bough(self, parent, k, az, arc, reach, r, turn=0.0, n=5, wave=5.0, end=0.16, ease=0.85, role="limb", kink=0.0):
        """부모의 마디 k에서 방위 az로 뻗는 가지. arc는 밑에서 끝까지 수평에서 든 각을 고르게 적은 것이고 turn은 그동안 옆으로 도는 각이다.
        kink는 마디마다 좌우로 번갈아 꺾이는 각이다."""
        at, sway = [parent.at[k]], self.hand(-1, 1) > 0
        stops = np.linspace(0.0, 1.0, len(arc))
        for i in range(n):
            t = (i + 0.5) / n
            lift = math.radians(float(np.interp(t, stops, arc)) + self.hand(-wave, wave) * 0.6)
            side = math.radians(az + turn * t + self.hand(-wave, wave) + (0 if i == 0 else kink if (i + sway) % 2 else -kink))
            at.append(at[-1] + (ray(side) * math.cos(lift) + Y * math.sin(lift)) * reach / n)
        width = [r * (end + (1 - end) * (1 - i / n) ** ease) for i in range(n + 1)]
        return self.join(Limb(at, width, role, parent, k))

    def prune(self, limb):
        """줄기나 가지의 옆구리에서 비어져 나온 작은 가지를 걷는다. 그 가지와 거기 단 잎은 그리지 않는다.
        적은 것과 난수의 차례는 남으므로 다른 가지의 굽이와 골, 잎의 자리와 밝기는 그대로다."""
        limb.drawn = False
        return limb

    def snag(self, parent, k, az, size, lift=18.0, firm=False):
        """꺾인 가지의 밑동. 줄기의 먹선을 끊으므로 걷는다. firm이면 먼 그물에도 부모의 마디 k를 남긴다."""
        if firm:
            parent.firm.add(k)
        r = min(parent.r[k] * 0.34, 0.05 * size + 0.012)
        return self.prune(self.bough(parent, k, az, (lift, lift + 14), parent.r[k] + 0.26 * size, r, turn=self.hand(-20, 20), n=3, end=0.55, role="snag"))

    def flare(self, foot, width, count, keep, span=(2.4, 3.6), thick=(0.25, 0.40), first=0.0, tilt=0.0, seed=55, grain=(0, 0)):
        """땅으로 퍼지는 뿌리. foot는 줄기 밑의 속심이다. 둘레에 count개를 벌려 적고 keep에 든 차례의 것만 그린다.
        고리 다섯이고 셋째가 땅에 닿으며 끝은 땅속이다.
        grain은 근경과 중경에서 수피의 결을 고르는 차례다. 바꾸면 뿌리의 겉이 달라지므로 전체 맵의 접지를 다시 검사한다."""
        self.grain, self.keep = grain, keep
        f = Random(self.seed + seed).uniform
        foot = np.asarray(foot, float)
        for i in range(count):
            a = first + i * TAU / count + f(-0.14, 0.14)
            w, s = width * f(*thick), width * f(*span)
            base = vec(foot[0], 0.0, foot[2]) * 0.9
            at = [base + 0.37 * width * ray(a) + Y * 0.42,
                  base + 0.90 * width * ray(a + 0.05) + Y * 0.21,
                  base + s * 0.58 * ray(a - 0.09 + tilt) + Y * 0.045,
                  base + s * 0.87 * ray(a + 0.06 + tilt) - Y * 0.075,
                  base + s * ray(a + 0.12 + tilt) - Y * 0.22]
            self.roots.append(Limb(at, [w * 1.10, w, w * 0.62, w * 0.30, 0.005], "root"))

    # ---- 잎이 달릴 자리 ---------------------------------------------------------

    def hold(self, limb, k, least):
        """잎 뭉치나 잔가지 다발을 든 마디를 그보다 가늘지 않게 한다. 밑은 그대로 두고 끝까지 고르게 가늘어지도록 다시 매긴다."""
        k %= len(limb.at)
        thick, thin = limb.r[0], limb.r[k]
        least = min(least, 0.85 * thick)
        if limb.parent and thin < least:
            limb.r = [least + (thick - least) * (r - thin) / (thick - thin) for r in limb.r]
        return k

    def crown(self, limb, size, tilt=0.0, light=0.0, k=-1, az=None):
        """가지의 마디에 잎 뭉치 하나를 단다. 밝기는 다 지은 뒤 높이와 바깥쪽에 맞춰 매긴다(tone)."""
        k = self.hold(limb, k, TIP[self.kind])
        d = limb.at[k] - limb.at[k - 1]
        self.crowns.append([limb.at[k], size, math.atan2(d[2], d[0]) if az is None else math.radians(az), tilt, light, limb, k])

    def spread(self, limb, size, rise=0.1, count=3, fan=60.0, reach=0.5, light=0.0, k=-1, flat=0.0):
        """가지 끝을 잔가지 여럿으로 나누고 저마다 잎 뭉치를 단다."""
        k = self.hold(limb, k, 0.024 * size)
        base = math.degrees(math.atan2(*(limb.at[k] - limb.at[k - 1])[[2, 0]]))
        for j in range(count):
            side = j - (count - 1) / 2
            az = base + side * fan * self.hand(0.85, 1.2) + self.hand(-9, 9)
            lift = math.degrees(math.atan2(rise + (0.28 if abs(side) < 0.6 else -0.06), 1.0)) * (1 - flat)
            long = size * reach * self.hand(0.8, 1.25) * (0.95 if abs(side) < 0.6 else 1.12)
            twig = self.bough(limb, k, az, (lift + 10, lift), long, min(0.027 * size + 0.006, limb.r[k] * 0.9), n=2, wave=4, end=0.3, role="twig")
            self.crown(twig, size * self.hand(0.84, 1.05), rise * 0.6, light + (0.09 if abs(side) < 0.6 else -0.05))

    def whip(self, limb, size, fall, k=-1, az=None, light=0.0):
        """활처럼 휜 가지에서 늘어지는 가지 다발."""
        k = self.hold(limb, k, TIP[self.kind])
        d = limb.at[k] - limb.at[k - 1]
        self.whips.append([limb.at[k], size, math.atan2(d[2], d[0]) if az is None else math.radians(az), fall, light, limb, k])

    def tone(self, low=0.37, high=0.74):
        """수관의 밝기. 높고 바깥에 있는 뭉치가 밝다."""
        rows = self.crowns + self.whips
        at = np.array([r[0] for r in rows])
        y = (at[:, 1] - at[:, 1].min()) / max(0.5, float(np.ptp(at[:, 1])))
        out = np.hypot(at[:, 0] - at[:, 0].mean(), at[:, 2] - at[:, 2].mean())
        out = out / max(0.5, out.max())
        for row, a, b in zip(rows, y, out):
            row[4] = clamp(low + (high - low) * (0.80 * a + 0.20 * b) + row[4], 0.24, 0.84)
        return self


class Sheet:
    """그물 한 겉면. 점 하나가 자리 3, 법선 3, UV 2, 색 4칸이다."""

    def __init__(self):
        self.rows, self.order = [], []

    def add(self, p, n, u, v, r, g, b, a=1.0):
        self.rows.append((*p, *n, u, v, clamp(r), clamp(g), clamp(b), a))
        return len(self.rows) - 1

    def quad(self, i, j, k, l):
        self.order += (i, j, k, i, k, l)

    def pack(self):
        rows = np.array(self.rows, dtype="<f4")
        order = np.array(self.order, dtype="<u4")
        assert np.isfinite(rows).all() and order.max() < len(rows)
        assert np.abs(np.linalg.norm(rows[:, 3:6], axis=1) - 1).max() < 1e-3
        return rows, order


# 굵기마다 둘레를 나누는 수. 줄기가 굵을수록 모가 많다. 행은 (이보다 굵으면, 가까이, 중간, 멀리)
SIDES = {"woodland": ((0.225, 13, 7, 5), (0.09, 8, 5, 4), (0.035, 6, 4, 3), (0.0, 3, 3, 3)),
         "gorge": ((0.24, 14, 8, 6), (0.105, 9, 5, 4), (0.039, 6, 4, 3), (0.0, 4, 3, 3)),
         "birch": ((0.19, 11, 7, 5), (0.085, 9, 6, 4), (0.030, 5, 3, 3), (0.0, 3, 3, 3))}
# 이보다 가는 가지는 관 대신 엇갈린 종이 띠로 그린다(거리마다)
RIBBON = {"woodland": (0.0115, 0.040, 0.050), "gorge": (0.018, 0.050, 0.062), "birch": (0.0, 0.0, 0.060)}


class Skin:
    """골격 하나를 한 거리의 그물로 입힌다."""

    def __init__(self, habit, lod):
        self.h, self.lod, self.kind = habit, lod, habit.kind
        self.bark, self.tint = BARK[habit.kind]
        self.family = {"bark": "woodland", "gorge_bark": "gorge", "birch_bark": "birch"}[self.bark]
        self.wood, self.leaf = Sheet(), Sheet()
        self.grain = Random(habit.seed + 54321).uniform
        self.bones = []  # 검사에 쓴다. (골격의 가지, 고리의 자리들, 반지름들, 관이면 점 번호의 처음과 끝)
        for limb in habit.limbs:
            if not self.skips(limb):
                self.tube(*self.path(limb), limb) if limb.drawn else self.omit(self.path(limb)[1])
        if lod < 2:
            # 가지를 고쳐도 뿌리의 겉은 그대로 남도록 결을 따로 고른다
            self.grain = Random(habit.seed + 54321).uniform
            for _ in range(habit.grain[lod]):
                self.grain(0.0, TAU)
            for i, limb in enumerate(habit.roots):
                if i in habit.keep:
                    self.tube(limb.at, limb.r, limb, root=True)
                else:  # 결의 난수는 그린 셈으로 넘긴다. 남은 뿌리가 바뀌지 않는다
                    self.grain(0.0, TAU)
        self.clumps = []  # 잎 뭉치마다 (든 가지, 달린 자리, 잎 색인의 처음과 끝)
        from leaves import dress
        dress(self)
        if lod < 2:  # 원경의 잎판은 모두 가지 끝에서 난다
            self.prop()

    # ---- 줄기 ------------------------------------------------------------------

    def skips(self, limb):
        """먼 그물에서 빼는 가지. 잎판의 밑이 떠 보이지 않을 만큼 짧은 잔가지다."""
        return limb.role == "twig" and self.lod == 2 and np.linalg.norm(limb.tip - limb.at[0]) < 0.28

    def omit(self, r):
        """걷은 가지의 차례를 넘긴다. 뒤에 그리는 가지의 골과 띠가 기운 쪽이 그대로 남는다."""
        if max(r) >= RIBBON[self.family][self.lod]:
            self.grain(0.0, TAU)
        self.bones.append((None, [], [], None))

    def prop(self):
        """제 가지에 닿지 않는 잎 뭉치를 받친다. 재는 자와 받침의 모양은 수형 0~2와 같다(trees/hold.py)."""
        drawn = {id(limb): (at, r) for limb, at, r, span in self.bones}
        leaf = np.array(self.leaf.rows)[:, :3], np.array(self.leaf.order)
        for i, at, r in hold.props([(*drawn[id(limb)], *rest) for limb, *rest in self.clumps], *leaf):
            host = self.clumps[i][0]
            if self.lod:  # 중경은 잎판이 적어 받침의 길이 근경과 다르다. 거리가 바뀔 때 튀지 않게 굵은 가지로 치는 3 cm보다 가늘게 한다
                r = [min(w, 0.029) for w in r]
            self.tube(at, r, Limb(at, r, "prop", host, int(np.linalg.norm(np.array(host.at) - at[0], axis=1).argmin())))

    def path(self, limb):
        """이 거리에서 쓸 마디. 중간과 먼 그물은 눈에 띄지 않는 마디를 지운다. 아이의 밑이 부모 밖으로 나오게 되면 남긴다."""
        at, r = limb.at, limb.r
        sunk = int(limb.seat is not None)
        if sunk:  # 부모 속에서 시작하는 고리가 하나 더 있다
            core, out, wide = limb.seat
            # 먼 그물의 부모는 모가 적어 살이 얇다. 그만큼 깊이 묻는다
            at, r = [core + out * (0.55 if self.lod == 0 else 0.25)] + at, [wide * (1.0 if self.lod == 0 else 0.8)] + r
        if self.lod == 0:
            return at, r
        slack = (0.0, 0.050, 0.110)[self.lod]
        most = (0.0, 32.0, 42.0)[self.lod]  # 지운 뒤 한 마디에서 꺾일 수 있는 각
        room = {0: 0.0, len(at) - 1: 0.0} | {k + sunk: self.room(limb, k) for k in range(1, len(limb.at) - 1)}
        keep = list(range(len(at)))
        while True:
            best = None
            for i in range(1, len(keep) - 1):
                k = keep[i]
                a, b = at[keep[i - 1]], at[keep[i + 1]]
                part = [q for q in range(keep[i - 1] + 1, keep[i + 1])]
                away = max(_off(at[q], a, b) for q in part)
                thin = max(abs(r[q] - np.interp(_along(at[q], a, b), (0, 1), (r[keep[i - 1]], r[keep[i + 1]]))) for q in part)
                cost = max(away, thin)
                if limb.r[0] > 0.1 and np.linalg.norm(b - a) > (0.0, 1.5, 2.0)[self.lod]:
                    continue  # 물감이 나무마다 몸을 다르게 휘므로 마디가 너무 성기면 가지의 밑이 몸에서 벌어진다
                if cost < min([slack] + [room[q] for q in part if q in room]) and self.bends(at, keep[:i] + keep[i + 1:]) < most and (best is None or cost < best[0]):
                    best = (cost, i)
            if best is None:
                break
            del keep[best[1]]
        return [at[k] for k in keep], [r[k] for k in keep]

    def room(self, limb, k):
        """아이가 나온 마디를 지웠을 때 부모의 겉이 비켜도 되는 거리. 이 안이면 아이의 밑은 여전히 부모의 속에 있다."""
        if self.lod == 2 and k in limb.firm:
            return 0.0
        kids = [c.r[0] for c in self.h.limbs if c.parent is limb and c.knot == k and c.role != "snag"]
        room = max(0.0, 0.5 * (limb.r[k] - max(kids))) if kids else 9.0
        if any(row[0] is limb.at[k] for row in self.h.crowns + self.h.whips):
            room = min(room, (0.0, 0.03, 0.07)[self.lod])
        return room

    @staticmethod
    def bends(at, keep):
        out = 0.0
        for a, b, c in zip(keep, keep[1:], keep[2:]):
            out = max(out, math.degrees(math.acos(clamp(unit(at[b] - at[a]) @ unit(at[c] - at[b]), -1, 1))))
        return out

    def tube(self, at, r, limb, root=False):
        """마디를 지나는 관을 세운다."""
        lod, wide = self.lod, max(r)
        if wide < RIBBON[self.family][lod] and not root:
            return self.ribbon(at, r, limb)
        row = next(s for s in SIDES[self.family] if wide > s[0])
        sides = (6, 3, 3)[lod] if root else row[1 + lod]
        if root and self.family == "birch":
            sides = 5 - lod
        d = [unit(at[min(i + 1, len(at) - 1)] - at[max(i - 1, 0)]) for i in range(len(at))]
        parent = limb.parent
        # 부모의 겉을 뚫고 나오는 데까지의 길이. 거기가 조금 부푼다
        collar = None
        if parent is not None and lod < 2 and wide > 0.02 and limb.seat is None:
            core = parent.r[limb.knot]
            lean = math.sqrt(max(0.08, 1 - float(d[0] @ parent.way(limb.knot)) ** 2))
            collar = (min(core / lean, 2.2 * core), core)
        rings, gone = [], 0.0
        for i in range(len(at) - 1):
            long = float(np.linalg.norm(at[i + 1] - at[i]))
            bend = math.degrees(math.acos(clamp(d[i] @ d[i + 1], -1, 1)))
            cut = 1
            if lod == 0:
                cut = int(clamp(math.ceil(max(long / (0.55 if wide > 0.09 else 0.75), bend / 16.0)), 1, 4))
                if root:
                    cut = 2 if wide > 0.06 else 1
            elif lod == 1 and not root and bend > (22 if wide > 0.16 else 33):
                cut = 2
            marks = {j / cut for j in range(cut)}
            if lod == 0 and collar and wide > 0.045:
                for s in (collar[0] * 0.92, collar[0] + collar[1] * 1.1):
                    t = (s - gone) / long
                    if 0.04 < t < 0.96 and min(abs(t - m) for m in marks) > 0.10:
                        marks.add(t)
            for t in sorted(marks):
                rings.append((hermite(at[i], at[i + 1], d[i], d[i + 1], t), r[i] + (r[i + 1] - r[i]) * t, gone + long * t))
            gone += long
        rings.append((at[-1], r[-1], gone))
        if collar:
            s0, core = collar
            full = []
            for p, w, s in rings:
                swell = 0.34 if s <= s0 else 0.34 * math.exp(-((s - s0) / (0.95 * core + 0.01)) ** 2)
                full.append((p, min(w * (1 + swell), core * 0.93) if s <= s0 * 1.02 else w * (1 + swell), s))
            rings = full
        normal = None
        phase = self.grain(0.0, TAU)
        first = len(self.wood.rows)
        for i, (p, w, s) in enumerate(rings):
            way = unit(rings[min(i + 1, len(rings) - 1)][0] - rings[max(i - 1, 0)][0])
            if normal is None:
                normal = X if abs(way[0]) < 0.85 else Z
            normal = unit(normal - way * float(normal @ way))
            aside = np.cross(way, normal)
            for j in range(sides + 1):
                u = j / sides
                self.rim(p, w, s, u, normal, aside, phase, root)
                k = len(self.wood.rows) - 1
                if i and j:
                    self.wood.quad(k - sides - 2, k - 1, k, k - sides - 1)
        if not root and r[-1] > 0.004:
            self.cap(rings, sides)
        self.bones.append((limb, [q[0] for q in rings], [q[1] for q in rings], (first, len(self.wood.rows))))

    def rim(self, p, w, s, u, normal, aside, phase, root):
        """고리의 점 하나. 수종마다 수피의 골과 색의 뜻이 다르다."""
        a = u * TAU
        n = normal * math.cos(a) + aside * math.sin(a)
        if self.family == "woodland":
            rib = 0.057 * math.sin(a * 3 + phase + s * 0.87) + 0.04 * math.sin(a * 5 + s * 2.7 + phase * 0.6)
            self.wood.add(p + n * w * (1 + rib * (1.12 if p[1] < 0.55 else 1.0)), n, u, s * 0.66, self.tint, w * 3.3, 0.52 + rib * 2.3)
        elif self.family == "gorge":
            across = aside * math.cos(a) - normal * math.sin(a)
            h, l = a * 4 + phase + s * 0.96 + math.sin(s * 1.76) * 0.40, a * 3 - phase * 0.7 - s * 0.61
            deep = GORGE[self.kind] * (1.19 if p[1] < 0.8 else 1.0) * (1.0 if w > 0.05 else 0.5)
            rib = deep * (math.sin(h) + 0.46 * math.sin(l))
            m = unit(n - across * deep * (2.5 * math.cos(h) + 0.81 * math.cos(l)))
            self.wood.add(p + n * w * (1 + rib), m, u, s * 0.57, self.tint, w * 3.4, 0.5 + rib * 2.35)
        else:
            grey = clamp(w * 4.6275, 1 / 255, 1.0)
            self.wood.add(p + n * w * (1 + 0.037 * math.cos(3 * a + s * 2)), n, u, s * 0.66, grey, grey, grey)

    def cap(self, rings, sides):
        """드러난 끝을 둥글게 막는다."""
        p, w, s = rings[-1]
        way = unit(p - rings[-2][0])
        k = len(self.wood.rows) - sides - 1
        last = self.wood.rows[k]
        tip = self.wood.add(p + way * w * 0.55, way, 0.5, last[7] + 0.01, *last[8:12])
        for j in range(sides):
            self.wood.order += (k + j, tip, k + j + 1)

    def ribbon(self, at, r, limb):
        """가는 가지의 종이 띠. 마디마다 점 둘을 두고 한 줄로 잇는다. 가까운 데와 굵은 것은 속심이 같은 두 장을 엇갈린다.
        한 장뿐인 띠는 비스듬히 세워 옆에서도 아래에서도 폭이 남는다."""
        pair = max(r) > (0.006, 0.014, 0.030)[self.lod]
        part = [unit(b - a) for a, b in zip(at, at[1:])]
        way = [part[0]] + [unit(a + b) for a, b in zip(part, part[1:])] + [part[-1]]
        long = [0.0] + list(np.cumsum([np.linalg.norm(b - a) for a, b in zip(at, at[1:])]))
        lean = 0.75 if len(self.bones) % 2 else -0.75  # 세운 띠가 기운 각(라디안)
        flats, flat = [], None
        for w in way:
            up = Y - w * w[1]  # 가지에 곧은 위쪽. 가지가 설수록 짧다
            level = math.sqrt(float(up @ up))
            aim = math.cos(lean) * up + math.sin(lean) * np.cross(w, up)
            if flat is None:
                flat = aim if level > 0.2 else np.cross(w, X)
            else:
                flat = unit(flat - w * float(flat @ w))
                flat = flat + aim * (1 if aim @ flat > 0 else -1)
            flat = unit(flat - w * float(flat @ w))
            flats.append(flat)
        for turn in (0, 1)[:1 + pair]:
            k = len(self.wood.rows)
            for p, thick, w, flat, s in zip(at, r, way, flats, long):
                over = np.cross(w, flat)
                a, n = (over, flat) if turn else (flat, over)
                for side in (-1, 1):
                    spot, u = p + side * a * thick * 1.15, 0.5 + side * 0.24
                    if self.family == "birch":
                        grey = clamp(thick * 4.6275, 1 / 255, 1.0)
                        self.wood.add(spot, n, u, s * 0.66, grey, grey, grey)
                    else:
                        self.wood.add(spot, n, u, s * 0.6, self.tint, thick * (3.3 if self.family == "woodland" else 3.4), 0.52)
            for j in range(k, len(self.wood.rows) - 2, 2):
                self.wood.quad(j, j + 1, j + 3, j + 2)
        self.bones.append((limb, list(at), list(r), None))

    def write(self, path):
        """겉면 둘을 굽기 전의 이진 파일로 적는다."""
        with open(path, "wb") as f:
            f.write(struct.pack("<I", 2))
            for name, sheet in ((self.bark, self.wood), (LEAF.get(self.kind, self.kind), self.leaf)):
                rows, order = sheet.pack()
                f.write(struct.pack("<III", len(name), len(rows), len(order)) + name.encode() + rows.tobytes() + order.tobytes())

    def triangles(self):
        return len(self.wood.order) // 3, len(self.leaf.order) // 3


def _along(p, a, b):
    d = b - a
    return clamp(float((p - a) @ d) / max(1e-9, float(d @ d)))


def _off(p, a, b):
    return float(np.linalg.norm(p - (a + (b - a) * _along(p, a, b))))
