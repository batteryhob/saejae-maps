#!/usr/bin/env python3
"""물에 들거나 둑에 섰을 때 보이는 빈 풀빛 땅에 낮은 식생만 덧심는다. art/shared/edge/<맵>.json의 herbs 끝에 잇고, 옛 행과 다른 파일은 그대로 둔다.

  python3 -B tools/woodland/audit/census.py --game <지금 프로젝트> --out <전수> --maps fghi
  python3 -B tools/woodland/placement/infill/banks.py --before <지금 프로젝트> --census <전수> --out <새 폴더> f g h i

실제로 선 포기는 전수 조사의 좌표를 쓴다. 고친 장부는 <out>/game/art/shared/edge/에, 전후 수는 <out>/<맵>/banks.json에 남는다.
--look을 주면 재기만 하고 심지 않는다.
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from scipy import ndimage as ndi
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import breadth_first_order
from scipy.spatial import cKDTree

from build import SEED, Map, Work, f32
from stands import route_eyes, seen
from sward import SCALE, SIZE, drift, tide
from terrain import BRINK, KEEP, LOW, PATH, WALK, WATER, Land, Spots, poses, smooth
from wash import _water

CLIMB = math.tan(math.radians(40.))  # land.gd의 WALKS. 걸어 오르는 한계
JUMP = 1.1  # player.gd의 점프 높이 1.2 m에서 여유를 뺐다
BANK = 3.  # land.gd의 BANK. 물가에서 이만큼까지를 둑으로 본다
VIEW = 28.  # 낮은 식생이 그려지는 거리 안쪽
AREA = 1.13  # 둘레 4 ㎡. 한 자리의 성김을 이 안의 포기 수로 잰다
THIN = 6  # 4 ㎡에 이보다 적으면 땅이 매끈해 보인다. 우거진 풀밭은 13~16포기다
BARE = 1.  # audit/census.py의 빈자리. 가장 가까운 포기가 이보다 멀다
FALL = 40.  # 폭포 둘레
APART = .32  # 포기 사이의 가장 좁은 간격
TURF = (.52, 1.)  # 평지와 그늘에 서는 풀의 배율. 키가 .4~.77 m로 실행 중에 나는 풀(.35~.72 m)과 이어진다
LENS, STEEP, SHADE = .9, .65, .45  # 카메라가 이만큼 바싹 붙는 33도 넘는 그늘 비탈에는 짧은 풀만 조금 성기게 둔다. 풀이 렌즈 앞을 검게 가린다
LIP = 1.5  # 물과 맞닿은 턱. 짧은 풀이 촘촘히 두른다
FOX = 8.  # 여우가 숨은 자리 둘레는 그대로 둔다
EDGE = {"a": .60, "d": .90, "f": .35}  # 물가에서 비우는 폭. 여름(G–I)은 모래와 자갈로 칠하는 띠라 더 넓다


def inside(land):
    """벽선 뒤 5 m의 바위 속. land.gd의 _flood와 같다. terrain.py의 front는 이름과 달리 벽선의 뒤쪽에 선다."""
    return land.front & (land.wall < 5.)


def reached(land):
    """걸어서 닿는 땅과, 거기서 뛰어내려야 닿는 땅. 게임처럼 면이 40도를 넘으면 오르지 못하고 미끄러져 내려가기만 한다."""
    walk = (land.bits & (WALK | PATH)) > 0
    for row in land.info["links"]:  # 다리에서는 양옆으로 떨어진다
        a, b = np.array(row["from"])[[0, 2]], np.array(row["to"])[[0, 2]]
        t = np.clip(((land.X - a[0]) * (b - a)[0] + (land.Z - a[1]) * (b - a)[1]) / ((b - a) ** 2).sum(), 0, 1)
        walk |= np.hypot(land.X - a[0] - t * (b - a)[0], land.Z - a[1] - t * (b - a)[1]) < row["w"] / 2 + 1.
    shut = inside(land)  # 벽 속과 바위. F의 협곡은 바위 둘이 막는다
    for row in land.info["solids"]:
        for x, _, z, turn in row["at"]:
            c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
            u, v = land.X - x, land.Z - z
            shut |= np.hypot((c * u - s * v) / (row["size"][0] / 2 + .5), (s * u + c * v) / (row["size"][2] / 2 + .5)) <= 1.
    walk &= ~shut
    stand = land.slope <= CLIMB
    nz, nx = land.y.shape
    name = np.arange(nz * nx).reshape(nz, nx)
    src, dst = [np.full(int(walk.sum()), nz * nx)], [name[walk]]
    for dj in range(-2, 3):
        for di in range(-2, 3):
            hop = max(abs(dj), abs(di)) == 2  # 두 칸은 뛰어넘기다
            if (dj, di) == (0, 0):
                continue
            here = slice(max(0, -dj), nz - max(0, dj)), slice(max(0, -di), nx - max(0, di))
            there = slice(max(0, dj), nz - max(0, -dj)), slice(max(0, di), nx - max(0, -di))
            rise = land.y[there] - land.y[here]
            ok = stand[here] & stand[there] & (rise <= (JUMP if hop else CLIMB * math.hypot(dj, di) + .05))
            ok = (ok if hop else ok | (rise <= 0)) & ~shut[there] & ~shut[here]
            src.append(name[here][ok])
            dst.append(name[there][ok])
    src, dst = np.concatenate(src), np.concatenate(dst)
    graph = coo_matrix((np.ones(len(src), np.int8), (src, dst)), shape=(nz * nx + 1,) * 2).tocsr()
    got = breadth_first_order(graph, nz * nx, return_predecessors=False)
    out = np.zeros(nz * nx + 1, bool)
    out[got] = True
    return walk, out[:-1].reshape(nz, nx) & ~walk


def lenses(land, x, z, y):
    """이 자리에 선 사람을 열여섯 방향에서 보는 카메라. 뒤로 5.4 m, 위로 2.3 m이고 비탈에 닿으면 당겨진다."""
    out = []
    for turn in np.arange(16) * math.tau / 16:
        at = np.stack([x, y + 1.5, z], -1)
        open_ = np.ones(len(x), bool)
        for t in np.linspace(.1, 1., 14):
            a, b, h = x + 5.4 * t * math.cos(turn), z + 5.4 * t * math.sin(turn), y + 1.5 + .77 * t
            open_ &= ndi.map_coordinates(land.y, [b - land.z0 - .5, a - land.x0 - .5], order=1, mode="nearest") < h - .25
            at[open_] = np.stack([a, h, b], -1)[open_]
        out.append(at)
    return np.concatenate(out)


def spread(rng, x, z, gap):
    """고른 간격으로 남긴 점의 번호."""
    kept, out = Spots(), []
    for n in rng.permutation(len(x)):
        if not any(True for _ in kept.near(x[n], z[n], gap)):
            kept.add(x[n], z[n])
            out.append(n)
    return np.array(out, int)


def nearest(land, eyes, j, i, up=.35, reach=VIEW):
    """이 칸의 낮은 포기가 보이는 가장 가까운 시점까지의 거리. 안 보이면 무한대다."""
    x, z, y = land.X[j, i], land.Z[j, i], land.y[j, i] + up
    best = np.full(len(x), np.inf)
    t = np.linspace(.05, .96, 30)[:, None]
    for ex, ez, ey in eyes:
        d = np.hypot(x - ex, z - ez)
        pick = np.flatnonzero((d < reach) & (d < best))
        if not len(pick):
            continue
        px, pz, py = ex + (x[pick] - ex) * t, ez + (z[pick] - ez) * t, ey + (y[pick] - ey) * t
        ground = ndi.map_coordinates(land.y, [pz - land.z0 - .5, px - land.x0 - .5], order=1, mode="nearest")
        clear = pick[(ground < py).all(0)]
        best[clear] = d[clear]
    return best


def kind_of(m, rng, x, z, slope, shade, fall):
    """풀 사이에 양치와 잎 넓은 비비추, 꽃이 무리로 든다. 그늘과 물보라에는 양치, 볕 드는 굽이에는 꽃이다. 관목과 억새는 심지 않는다."""
    d, v = drift(x, z), rng.random()
    damp = shade > .45 or fall < 14
    if m == "f":
        if d > .50:
            return "fern" if v < (.46 if damp else .30) else "grass"
        if d < -.60 and slope < .9:
            return "flower" if v < .24 else ("yellow" if v < .42 else "grass")
        return "grass" if v < .94 else "flower"
    if slope > .75 and damp and v < .10:
        return "rockfern"
    if d > .50:
        return "fern" if v < (.42 if damp else .28) else ("hosta" if v < .60 and damp and slope < .9 else "grass")
    if d < -.60 and slope < .9 and not damp:
        return "daylily" if v < .13 else ("flower" if v < .34 else "grass")
    return "grass" if v < .95 else "flower"


class Shore(Map):
    def __init__(self, work, m, census):
        super().__init__(work, m)
        self.rng = np.random.default_rng(SEED * 7 + ord(m))
        self.once("land.f32", lambda: work.godot(Path(__file__).with_name("land.gd"), m, self.at / "land"))
        self.once("before.bin", lambda: self.survey("before"))
        self.land = land = Land(self.at / "land", work.game / "art/shared/hanji.png")
        plants = np.load(census / f"plants/{m}.npz")
        self.shrub = plants["kind"] == "관목"
        self.stood, self.tall = plants["at"][:, [0, 2]].astype(float), plants["tall"].astype(float)
        self.fall = np.min([np.hypot(land.X - x, land.Z - z) for x, z in land.falls], axis=0) if land.falls else np.full(land.y.shape, 999.)
        self.eyes = self._eyes()
        self.open = self._open()
        j, i = np.nonzero(self.open)
        self.view = {}
        for who, eyes in self.eyes.items():
            self.view[who] = np.full(land.y.shape, np.inf)
            self.view[who][j, i] = nearest(land, eyes, j, i)
        self.near = np.minimum.reduce(list(self.view.values()))
        a, b = np.nonzero(self.feet)
        lens = cKDTree(lenses(land, land.X[a, b], land.Z[a, b], land.y[a, b]))
        self.lens = np.full(land.y.shape, 99.)
        self.lens[j, i] = lens.query(np.stack([land.X[j, i], land.y[j, i] + .35, land.Z[j, i]], -1))[0]
        self.trail = np.zeros(land.y.shape, bool)  # 산길에서 이미 보이던 곳. 앞 공정이 맡았다
        self.trail[j, i] = seen(land, route_eyes(land), land.X[j, i], land.Z[j, i], .5, 32) > 0

    def _eyes(self):
        """walk는 걸어서 닿는 물, bank는 걸어서 닿는 둑, drop은 뛰어내려야 닿는 물과 둑이다."""
        land = self.land
        walk, drop = reached(land)
        stand = (land.slope <= CLIMB) & ~inside(land)
        wet = (land.bits & WATER) > 0
        side = ~wet & (land.shore <= BANK)
        self.feet = walk & stand & (wet | side)
        out = {}
        for who, mask in (("walk", walk & wet), ("bank", walk & side), ("drop", drop & (wet | side))):
            j, i = np.nonzero(mask & stand)
            n = spread(np.random.default_rng(SEED), land.X[j, i], land.Z[j, i], 3.2)
            out[who] = np.c_[land.X[j, i][n], land.Z[j, i][n], land.y[j, i][n] + 2.3] if len(n) else np.zeros((0, 3))
        return out

    def _open(self):
        """심어도 되는 풀빛 땅. 모래와 자갈로 칠한 물가, 벽 앞뒤, 전투터와 물건 곁, 여우 둘레는 뺀다."""
        land, bits = self.land, self.land.bits
        out = ((bits & LOW) > 0) & ((bits & (PATH | WATER | BRINK | KEEP)) == 0) & ~land.busy & (land.paint > .5) & (land.slope < 1.17)
        by = land.wall < 12
        out &= ~by | (land.edge >= 3.) & (land.wall >= np.where(land.front, 2.2, 5.))  # 붙고 떨어지는 발치는 5 m
        out &= land.shore >= EDGE.get(self.m, .90)
        if self.m >= "g":
            wet = _water((2 * land.nx, 2 * land.nz), np.array(land.info["banks"], np.float32), np.array([land.x0, land.z0], np.float32)).T
            out &= ndi.uniform_filter(wet.astype(np.float32), 4)[1::2, 1::2] < .30  # hills.gdshader가 모래로 덮는 몫
        for row in land.info["props"]:
            if row["kind"] == "fox":
                out &= np.hypot(land.X - row["at"][0], land.Z - row["at"][2]) > FOX
        return out

    def measure_bare(self, extra=()):
        """물과 둑에서 보이는 심어도 되는 땅의 [넓이, 1 m 안에 포기가 없는 넓이, 둘레 4 ㎡에 여섯 포기가 안 되는 넓이, ㎡당 포기의 중앙값]."""
        land = self.land
        tree = cKDTree(np.r_[self.stood, np.array(extra, float).reshape(-1, 2)])
        spots = np.stack([land.X, land.Z], -1).reshape(-1, 2)
        gap = self.gap = tree.query(spots)[0].reshape(land.y.shape)
        crowd = np.zeros(land.y.shape, int)
        crowd[self.open] = tree.query_ball_point(spots[self.open.ravel()], AREA, return_length=True)
        count = lambda q: [int(q.sum()), int((q & (gap > BARE)).sum()), int((q & (crowd < THIN)).sum()), round(float(np.median(crowd[q])) / 4, 2) if q.any() else 0.]
        out = {}
        for who, seen_ in self.view.items():
            out[who] = count(np.isfinite(seen_))
        q = np.isfinite(self.near)
        out["all"], out["not_from_trail"] = count(q), count(q & ~self.trail)
        out["fall"], out["within_12m"], out["lip"] = count(q & (self.fall < FALL)), count(self.near < 12), count(q & (land.shore < LIP))
        return out

    def plan(self):
        """성긴 곳만 옆 풀밭의 빽빽함까지 메운다. 가까이 보이는 물가가 촘촘하고, 결이 낮은 곳은 붓자국을 남긴다."""
        land, rng, m = self.land, self.rng, self.m
        trees, stones = poses(self.start)
        stones, stems = Spots(stones), Spots((t[2], t[3], 0., None) for t in trees)
        shrubs = Spots((x, z, .3 + .35 * h, None) for (x, z), h in zip(self.stood[self.shrub], self.tall[self.shrub]))
        j, i = np.nonzero(np.isfinite(self.near))
        pick = rng.permutation(np.repeat(np.arange(len(j)), 14))
        x, z = land.x0 + i[pick] + rng.random(len(pick)), land.z0 + j[pick] + rng.random(len(pick))
        tree = cKDTree(self.stood)
        old, crowd = tree.query(np.c_[x, z])[0], tree.query_ball_point(np.c_[x, z], AREA, return_length=True)
        here = lambda f: ndi.map_coordinates(f, [z - land.z0 - .5, x - land.x0 - .5], order=1, mode="nearest")
        shores = here(land.shore)
        room = np.minimum(here(land.edge), shores) - .06  # 길과 물에 잎이 걸치지 않는 반지름
        wave = smooth(-1.3, 1., tide(1.7 * x, 1.7 * z) + .55 * drift(x, z))
        mine, rows = Spots(), []
        for a, b, d, n, w, jj, ii, shore, free in zip(x, z, old, crowd, wave, j[pick], i[pick], shores, room):
            far, fall, lip = self.near[jj, ii], self.fall[jj, ii], shore < LIP
            slope, shade = land.slope[jj, ii], land.shelter[jj, ii]
            close = self.lens[jj, ii] < LENS and slope > STEEP and shade > SHADE
            near = 1. - .72 * float(smooth(7., 26., far))
            if fall < FALL:
                near = max(near, 1. - .45 * float(smooth(12., 26., far)))
            goal = 4 * ((2.6 + .8 * w) if lip else (1.6 + 1.5 * w)) * (.3 + .7 * near) * (.75 if close else math.hypot(1., slope))  # 비탈은 면이 넓다
            if d < APART or n >= goal or n + sum(1 for _ in mine.near(a, b, AREA)) >= goal:
                continue
            kind = kind_of(m, rng, a, b, slope, shade, fall)
            if close or SIZE[kind][0] * SCALE[kind][0] > free:
                kind = "grass"  # 물과 길 사이의 좁은 턱에도 짧은 풀만 든다
            space = APART * (1.15 if kind == "grass" else 1.5)
            low, high = TURF if kind == "grass" and (slope < .5 or shade > SHADE) else SCALE[kind]
            high = min(high, free / SIZE[kind][0], .62 if close else 9.)
            if high < low:
                continue
            scale = round(float(low + (high - low) * rng.random() * (.35 + .65 * float(smooth(.4, 2.4, shore)))), 3)  # 물가로 갈수록 낮다
            r = SIZE[kind][0] * scale
            if any(True for _ in mine.near(a, b, space)):
                continue
            if any(g < 1.02 * s + .55 * r + .06 for g, (_, _, s, _) in stones.near(a, b, 5.)) or any(g < s for g, (_, _, s, _) in shrubs.near(a, b, 2.)):
                continue
            if any(True for _ in stems.near(a, b, .62)):
                continue
            mine.add(a, b)
            rows.append([f"{kind}_1_{rng.integers(3)}", round(float(a), 3), round(float(b), 3), scale, round(float(rng.uniform(0, math.tau)), 4), "shore"])
        return rows

    def allowed(self, rows):
        """게임의 배치 규칙에 실제 반지름과 키를 대 보고, 단서로 가는 시선에 드는 포기도 뺀다."""
        size = [[r[1], r[2], round(SIZE[r[0].split("_")[0]][0] * r[3], 3), round(SIZE[r[0].split("_")[0]][1] * r[3], 3)] for r in rows]
        got = self.bars({"low": size, "rock": size})
        why, out = {}, []
        for row, low, rock in zip(rows, got["low"], got["rock"]):
            bars = [n for n in low.split(",") if n] + (["sight"] if "sight" in rock.split(",") else [])
            for name in bars:
                why[name] = why.get(name, 0) + 1
            if not bars:
                out.append(row)
        return out, why

    def touching(self, rows):
        """지면, 돌, 뿌리에 닿는 새 포기."""
        cells = {(math.floor(r[1] / 10), math.floor(r[2] / 10)) for r in rows}
        mine = {(f32(r[1]), f32(r[2])) for r in rows}
        return {(f32(p[0]), f32(p[2])) for _, *p in self.grass(self.at / "before.bin", cells)} & mine

    def run(self, look):
        from build import Survey
        report = {"map": self.m, "eyes": {k: len(v) for k, v in self.eyes.items()}, "before": self.measure_bare()}
        old = self.book.data["edge"]["herbs"]
        if not look:
            self.start = Survey(self.at / "before.bin")
            rows = self.plan()
            report["planned"] = len(rows)
            rows, report["refused"] = self.allowed(rows)
            for turn in range(4):
                self.book.data["edge"]["herbs"] = old + [self.herb(r) for r in rows]
                self.book.paths["edge"].write_text(self.text(self.book.data["edge"]))
                bad = self.touching(rows)
                report["touching"] = report.get("touching", 0) + len(bad)
                if not bad:
                    break
                rows = [r for r in rows if (f32(r[1]), f32(r[2])) not in bad]
            else:
                raise RuntimeError(f"{self.m}: contacts remain")
            saved = json.loads(self.book.paths["edge"].read_text())
            source = json.loads(self.book.text["edge"])
            if saved["herbs"][:len(old)] != source["herbs"] or {k: v for k, v in saved.items() if k != "herbs"} != {k: v for k, v in source.items() if k != "herbs"}:
                raise RuntimeError(f"{self.m}: the original rows changed")
            kinds = {}
            for r in rows:
                kinds[r[0].split("_")[0]] = kinds.get(r[0].split("_")[0], 0) + 1
            report.update(herbs=[len(old), len(saved["herbs"])], added=len(rows), kinds=kinds, after=self.measure_bare([r[1:3] for r in rows]))
        spots = np.argwhere(np.isfinite(self.near) & (self.gap > BARE) & ~self.trail)
        np.save(self.at / "bare.npy", spots)
        (self.at / "banks.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n")
        print(self.m, "DONE", json.dumps(report, ensure_ascii=False), flush=True)

    def text(self, data):
        return json.dumps(data, separators=(",", ":"), allow_nan=False) + ("\n" if self.book.text["edge"].endswith("\n") else "")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--before", type=Path, required=True)
    parser.add_argument("--census", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--look", action="store_true", help="재기만 한다")
    parser.add_argument("maps", nargs="+", metavar="맵", help="f g h i. --look이면 a d도 된다")
    args = parser.parse_args()
    before, out = args.before.resolve(strict=True), args.out.resolve()
    if not set(args.maps) <= set("adfghi" if args.look else "fghi") or out.is_relative_to(before):
        parser.error("Maps are f g h i (also a d with --look), and --out must be outside --before")
    out.mkdir(parents=True, exist_ok=True)
    work = Work(before, out)
    for m in dict.fromkeys(args.maps):
        Shore(work, m, args.census.resolve(strict=True)).run(args.look)


if __name__ == "__main__":
    main()
