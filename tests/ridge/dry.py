"""물이 찼을 때 발을 적시지 않고 어디까지 이어지는지, 못 잇는 곳은 어디를 몇 m 건너는지 잰다.

quick.py가 남긴 격자만 읽는다. 게임에는 물이 없으므로 수면은 예상값이다. 물길마다 골바닥에서 --depth만큼 차고 하류로 갈수록
높아지지 않는다고 놓은 뒤(water.py), 골바닥에서 이어진 자리 가운데 그 수면보다 낮은 땅을 모두 젖은 땅으로 센다.
바닥 폭으로 자르지 않으므로 길로 넘친 물도 그대로 드러난다.

마른 땅은 시작에서 걸어 닿는 칸(quick.py의 REACHED)에서 40도를 넘는 자리, 젖은 땅, 큰 바위를 뺀 것이다.
목의 폭은 마른 땅만 밟는 길 가운데 가장 넓은 길의 가장 좁은 자리다. 사람의 폭은 0.7 m(반지름 0.35 m)다.

join    시작에서 표적마다. 마른 길로 닿는가, 목의 폭과 자리, 못 닿으면 건너는 자리와 물의 길이와 깊이
over    물길이 아닌 길의 가운데가 젖는 구간. 여울이 아닌 자리가 나오면 물이 길로 넘친 것이다
walk   패드로 걸은 기록(replay.py의 폴더)의 틱마다 발이 수면 아래였는지. 실제 발의 자리를 쓴다
spots   물건, 관찰 지점, 전투터, 돌을 지물과 후보 사이이 땅에 붙었는지, 물에 잠기는지, 물까지 몇 m인지
plan    정북 평면. 젖은 땅(파랑), 마른 길(주황), 건너는 자리와 목

../river/tests/river/dry.py에서 가져왔다. 재는 법은 그대로다.

python3 -B tests/ridge/run.py tests/ridge/dry.py join --out SURVEY --map a --goals tests/ridge/goals/a.json --depth 0.2 0.25
"""
import argparse
import gzip
import heapq
import json
import math
from pathlib import Path
import sys

import numpy as np
from scipy.ndimage import binary_dilation, distance_transform_edt, label
from scipy.spatial import cKDTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
from quick import CELL, REACHED  # noqa: E402
from water import WALK, Site  # noqa: E402
from sight import grid_height  # noqa: E402

STEP = 0.25   # 재는 격자
BODY = 0.35   # 몸의 반지름
SIDE = 9.0    # 물길 가운데에서 물이 번졌는지 보는 거리. 더 넓히면 벼랑 끝처럼 가파른 자리의 옆 땅이 먼 상류의 높은 수면에 잠긴 것으로 잘못 나온다
WIDE = 4.0    # 한쪽 폭이 이보다 넓은 소는 그 가장자리에도 같은 수면의 줄을 놓아 바깥쪽까지 센다
EIGHT = np.ones((3, 3), int)


def steep(site, xs, zs):
    """여러 점의 지면 기울기(탄젠트). 높이를 읽는 삼각형과 같은 면이다."""
    H = site.H
    gx = np.clip((xs - site.x0) / CELL, 0, H.shape[1] - 1.001)
    gz = np.clip((zs - site.z0) / CELL, 0, H.shape[0] - 1.001)
    i, k = gx.astype(int), gz.astype(int)
    u, v = gx - i, gz - k
    a, b, c, d = H[k, i], H[k, i + 1], H[k + 1, i], H[k + 1, i + 1]
    one, top, near = np.abs(a - d) <= np.abs(b - c), u >= v, u + v <= 1
    dx = np.where(one, np.where(top, b - a, d - c), np.where(near, b - a, d - c))
    dz = np.where(one, np.where(top, d - b, c - a), np.where(near, c - a, d - b))
    return np.hypot(dx, dz) / CELL


def levels(site, depth):
    """물길마다 1 m 간격의 [x, z, 수면, 골바닥 x, z, 골바닥 고도]. 다른 물길로 드는 끝은 받는 물의 수면 아래로 내려가지 않는다."""
    done = {}

    def one(key):
        if key in done:
            return done[key]
        done[key] = []  # 서로 물고 도는 물길은 없다
        rows, last = site.down(key), None
        x, z = rows[-1][1], rows[-1][3]
        for other in site.streams:
            if other != key and site.edge(other, x, z) <= 0.5 and site.bed(site.down(other)[0])[1] <= site.bed(rows[-1])[1] + 0.5:
                found = one(other)
                if found:
                    near = min(found, key=lambda r: math.hypot(r[0] - x, r[1] - z))
                    last = max(last or -math.inf, near[2])
        done[key] = [(s[1], s[3], up, s[1] + s[4] * b[0], s[3] + s[5] * b[0], b[1]) for s, b, up in site.surface(key, depth, last)]
        return done[key]
    for key in site.streams:
        one(key)
    return done


class Land:
    """물이 depth만큼 찬 맵 한 장. 격자마다 땅, 수면, 걸을 수 있는지."""

    def __init__(self, site, depth, step=STEP):
        self.site, self.depth, self.step = site, depth, step
        x0, z0, wide, tall = site.info['bounds']
        self.x0, self.z0 = x0, z0
        xs, zs = np.arange(x0 + step / 2, x0 + wide, step), np.arange(z0 + step / 2, z0 + tall, step)
        self.X, self.Z = np.meshgrid(xs, zs)
        self.H = grid_height(site, self.X, self.Z)
        i = np.clip(((self.X - x0) / CELL).astype(int), 0, site.state.shape[1] - 1)
        k = np.clip(((self.Z - z0) / CELL).astype(int), 0, site.state.shape[0] - 1)
        self.walk = ((site.state[k, i] & REACHED) > 0) & (steep(site, self.X, self.Z) <= WALK)
        self.rock = self.stones()
        self.rows = levels(site, depth)
        self.up = self.water()
        self.wet = ~np.isnan(self.up)
        self.dry = self.walk & ~self.wet & ~self.rock
        self.room = distance_transform_edt(np.pad(self.dry, 1))[1:-1, 1:-1] * step

    def cell(self, x, z):
        h, w = self.H.shape
        return (min(max(int((z - self.z0) / self.step), 0), h - 1), min(max(int((x - self.x0) / self.step), 0), w - 1))

    def spot(self, c):
        return self.x0 + (c[1] + 0.5) * self.step, self.z0 + (c[0] + 0.5) * self.step

    def stones(self):
        out = np.zeros(self.H.shape, bool)
        for row in self.site.info['solids'].values():
            if row['kind'] not in ('boulder', 'pine'):
                continue
            for x, _, z, yaw in row['at']:
                a, b = (row['size'][0] / 2, row['size'][2] / 2) if row['kind'] == 'boulder' else (0.3, 0.3)
                r = max(a, b) + BODY + 1
                (k0, i0), (k1, i1) = self.cell(x - r, z - r), self.cell(x + r, z + r)
                part = slice(k0, k1 + 1), slice(i0, i1 + 1)
                c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
                dx, dz = self.X[part] - x, self.Z[part] - z
                u, v = dx * c - dz * s, dx * s + dz * c
                out[part] |= (u / (a + BODY)) ** 2 + (v / (b + BODY)) ** 2 <= 1
        return out

    def lanes(self):
        """수면을 읽는 줄들. 물길마다 가운데 줄, 폭이 WIDE보다 넓은 쪽은 가장자리 줄도. 마지막 열은 줄의 번호다."""
        out, count = [], 0
        for key in self.site.streams:
            lines = [self.rows[key]]
            for sign, n in ((1, 6), (-1, 7)):
                run = []
                for s, r in zip(self.site.down(key), self.rows[key]):
                    if s[n] > WIDE:
                        run.append((s[1] + sign * s[4] * s[n], s[3] + sign * s[5] * s[n], *r[2:]))
                    elif run:
                        lines.append(run)
                        run = []
                lines.append(run)
            for line in lines:
                out += [(*r, count) for r in line]
                count += 1
        return np.array(out)

    def water(self):
        """격자마다 수면(젖지 않으면 nan). 가장 가까운 물길의 수면보다 낮고 골바닥에서 이어진 자리만 센다."""
        out = np.full(self.H.shape, np.nan)
        rows = self.lanes()
        if not len(rows):
            return out
        (k0, i0), (k1, i1) = self.cell(rows[:, 0].min() - SIDE, rows[:, 1].min() - SIDE), self.cell(rows[:, 0].max() + SIDE, rows[:, 1].max() + SIDE)
        part = slice(k0, k1 + 1), slice(i0, i1 + 1)
        X, Z, H = self.X[part], self.Z[part], self.H[part]
        far, at = cKDTree(rows[:, :2]).query(np.stack([X, Z], -1), distance_upper_bound=SIDE)
        ok = np.isfinite(far)
        at = np.where(ok, at, 0)
        # 가까운 단면의 앞뒤 선분에 내린 발에서 수면을 잇는다. 급한 자리에서 단면 하나의 수면을 그대로 쓰면 옆이 어긋난다
        best, level = np.full(X.shape, np.inf), rows[at, 2]
        for back in (0, 1):
            a = np.clip(at - back, 0, len(rows) - 2)
            b = np.where(rows[a, 6] == rows[a + 1, 6], a + 1, a)
            ax, az = rows[a, 0], rows[a, 1]
            vx, vz = rows[b, 0] - ax, rows[b, 1] - az
            t = np.clip(((X - ax) * vx + (Z - az) * vz) / np.maximum(vx * vx + vz * vz, 1e-9), 0, 1)
            away = np.hypot(X - ax - vx * t, Z - az - vz * t)
            level = np.where(away < best, rows[a, 2] * (1 - t) + rows[b, 2] * t, level)
            best = np.minimum(best, away)
        low = ok & (H < level)
        names, _ = label(low, EIGHT)
        seeds = {names[k - k0, i - i0] for k, i in (self.cell(r[3], r[4]) for r in rows)} - {0}
        out[part] = np.where(np.isin(names, list(seeds)), level, np.nan)
        return out

    def stand(self, x, z, reach=3.0):
        """표적 곁에서 가장 넓은 마른 자리."""
        k, i = self.cell(x, z)
        r = round(reach / self.step)
        k0, i0 = max(k - r, 0), max(i - r, 0)
        part = np.where(np.hypot(self.X[k0:k + r + 1, i0:i + r + 1] - x, self.Z[k0:k + r + 1, i0:i + r + 1] - z) <= reach,
                        self.room[k0:k + r + 1, i0:i + r + 1], 0)
        if part.max() <= 0:
            return None
        at = np.unravel_index(np.argmax(part), part.shape)
        return int(at[0] + k0), int(at[1] + i0)

    def neck(self, a, b):
        """두 자리를 마른 땅만으로 잇는 길 가운데 가장 넓은 길의 가장 좁은 폭과 그 자리. 못 이으면 (0, None)."""
        names, _ = label(self.dry, EIGHT)
        if not names[a] or names[a] != names[b]:
            return 0.0, None
        low, high = 0.0, min(self.room[a], self.room[b])
        for _ in range(12):
            mid = (low + high) / 2
            names, _ = label(self.room > mid, EIGHT)
            if names[a] and names[a] == names[b]:
                low = mid
            else:
                high = mid
        names, _ = label(self.room > high + 1e-6, EIGHT)
        if not names[a] or names[a] == names[b]:
            return 2 * high, None  # 표적 자리보다 좁은 목이 없다
        # 이 폭보다 조금만 넓게 자르면 a의 덩어리에서 못 나온다. 거기서 b로 이어지는 첫 칸이 목이다
        one = names == names[a]
        rest, _ = label((self.room > low - 1e-6) & ~one, EIGHT)
        out = binary_dilation(one, EIGHT) & (rest == rest[b])
        if not rest[b] or not out.any():
            return 2 * high, None
        k, i = np.nonzero(out)
        n = int(np.argmin(self.room[k, i]))
        return 2 * high, (int(k[n]), int(i[n]))

    def path(self, a, b, least=0.0):
        """마른 땅에서 가장자리와 least보다 멀리 떨어진 가장 짧은 길."""
        return self.search(a, b, lambda c: self.room[c] > least, lambda c: 1.0 + 0.3 / (self.room[c] + 0.2))

    def search(self, a, b, ok, price):
        """두 칸씩 건너뛰며 찾는다. 건너뛴 칸도 지날 수 있어야 한다. 1 m의 값은 1보다 싸지 않다."""
        h, w = self.H.shape

        def left(c):
            return math.hypot(c[0] - b[0], c[1] - b[1]) * self.step
        cost, came, queue = {a: 0.0}, {a: None}, [(left(a), a)]
        while queue:
            guess, c = heapq.heappop(queue)
            if max(abs(c[0] - b[0]), abs(c[1] - b[1])) <= 1:
                out = [b] if c != b else []
                while c is not None:
                    out.append(c)
                    c = came[c]
                return out[::-1]
            run = cost[c]
            if guess > run + left(c) + 1e-9:
                continue
            for i in (-2, 0, 2):
                for j in (-2, 0, 2):
                    n, half = (c[0] + i, c[1] + j), (c[0] + i // 2, c[1] + j // 2)
                    if (i or j) and 0 <= n[0] < h and 0 <= n[1] < w and ok(n) and ok(half):
                        far = run + math.hypot(i, j) * self.step * (price(n) + price(half)) / 2
                        if far < cost.get(n, math.inf) - 1e-9:
                            cost[n], came[n] = far, c
                            heapq.heappush(queue, (far + left(n), n))
        return None

    def cross(self, a, b):
        """건너는 횟수가 가장 적고, 그 안에서 물의 길이가 가장 짧은 길. [(칸, 젖은 깊이)]"""
        land = self.walk & ~self.rock
        path = self.search(a, b, lambda c: land[c], lambda c: 60.0 if self.wet[c] else 1.0 + 0.3 / (self.room[c] + 0.2))
        return path and [(c, float(self.up[c] - self.H[c]) if self.wet[c] else 0.0) for c in path]

    def metres(self, path):
        return sum(math.hypot(q[0] - p[0], q[1] - p[1]) for p, q in zip(path, path[1:])) * self.step


def fords(land, path):
    """길이 젖는 자리들. [가운데 x, z, 젖은 길이, 가장 깊은 곳]"""
    out, run = [], []
    for c, deep in [*path, (None, 0.0)]:
        if deep > 0:
            run.append((c, deep))
        elif run:
            x, z = land.spot(run[len(run) // 2][0])
            out.append([round(x, 1), round(z, 1), round(land.metres([r[0] for r in run]) + land.step, 1), round(max(r[1] for r in run), 2)])
            run = []
    return out


def soaked(land):
    """물길이 아닌 길마다 가운데 1.2 m 폭이 젖는 구간. [길이에서의 처음, 끝, 가운데 x, z, 가장 깊은 곳]. 여울이 아닌 자리가 나오면 물이 길로 넘친 것이다."""
    out = {}
    for key, f in land.site.floors.items():
        if f['kind'] in ('stream', 'pad'):
            continue
        runs, run = [], []
        for s in [*land.site.stations(key, 0.5), None]:
            deep = 0.0
            if s:
                for side in (-0.6, -0.3, 0.0, 0.3, 0.6):
                    c = land.cell(s[1] + s[4] * side, s[3] + s[5] * side)
                    deep = max(deep, float(land.up[c] - land.H[c]) if land.wet[c] else 0.0)
            if deep > 0:
                run.append((s, deep))
            elif run:
                mid = run[len(run) // 2][0]
                runs.append([round(run[0][0][0], 1), round(run[-1][0][0], 1), round(mid[1], 1), round(mid[3], 1), round(max(r[1] for r in run), 2)])
                run = []
        if runs:
            out[key] = runs
    return out


def join(site, goals, depths):
    book = {}
    for depth in depths:
        land = Land(site, depth)
        rows = book[f'{depth:.2f}'] = {}
        at = {name: land.stand(*p) for name, p in goals['at'].items()}
        for a, b in goals['legs']:
            if at[a] is None or at[b] is None:
                rows[f'{a} → {b}'] = dict(error='마른 자리가 없다: ' + ', '.join(n for n in (a, b) if at[n] is None))
                continue
            wide, neck = land.neck(at[a], at[b])
            if wide > 0:
                path = land.path(at[a], at[b], min(wide / 2 * 0.98, 0.8) - 1e-6)
                rows[f'{a} → {b}'] = dict(dry=True, neck=round(wide, 2), at=[round(v, 1) for v in land.spot(neck)] if neck else None,
                                          metres=round(land.metres(path), 1), fords=[])
            else:
                path = land.cross(at[a], at[b])
                rows[f'{a} → {b}'] = dict(dry=False, neck=0.0, at=None, metres=round(land.metres([c for c, _ in path]), 1) if path else None,
                                          fords=fords(land, path) if path else None)
    return book


def report(book):
    for depth, rows in book.items():
        print(f'수면 깊이 {depth} m')
        for name, r in rows.items():
            if 'error' in r:
                print(f'  {name}: {r["error"]}')
            elif r['dry']:
                spot = f' 목 {tuple(r["at"])}' if r['at'] else ''
                print(f'  {name}: 마른 길 {r["metres"]} m, 가장 좁은 목 {r["neck"]:.1f} m{spot}')
            else:
                print(f'  {name}: 건넘 {len(r["fords"] or [])}번 / {r["metres"]} m. '
                      + ', '.join(f'({x}, {z}) 물 {m} m 깊이 {d}' for x, z, m, d in r['fords'] or []))


def records(folder):
    """replay.py의 결과 폴더 하나에서 몸이 있는 틱의 기록을 차례로."""
    for path in sorted(Path(folder).rglob('frames.jsonl*')):
        text = gzip.open(path, 'rt') if path.suffix == '.gz' else path.open()
        with text as rows:
            for line in rows:
                f = json.loads(line)
                if 'pos' in f:
                    yield f


def frames(folder):
    """패드 기록의 발 자리. [(틱, x, y, z, 접지)]"""
    for f in records(folder):
        yield f['tick'], *f['pos'], f.get('state')


def tread(site, folder, depths):
    """기록마다 젖은 구간. 발이 수면보다 낮은 틱을 잇는다."""
    seen = list(frames(folder))
    out = {}
    for depth in depths:
        land = Land(site, depth)
        runs, run, dry_m, wet_m, last = [], [], 0.0, 0.0, None
        for tick, x, y, z, state in seen:
            c = land.cell(x, z)
            deep = float(land.up[c]) - y if land.wet[c] else 0.0
            step = math.hypot(x - last[0], z - last[1]) if last else 0.0
            last = (x, z)
            if deep > 0:
                wet_m += step
                run.append((tick, x, z, deep))
            else:
                dry_m += step
                if run:
                    runs.append(run)
                    run = []
        runs += [run] if run else []
        # 한두 틱 물가를 스친 것을 하나로 묶는다
        joined = []
        for r in runs:
            if joined and r[0][0] - joined[-1][-1][0] < 20:
                joined[-1] += r
            else:
                joined.append(list(r))
        out[f'{depth:.2f}'] = dict(ticks=len(seen), wet_ticks=sum(len(r) for r in runs), dry_m=round(dry_m, 1), wet_m=round(wet_m, 1), runs=[
            dict(ticks=[r[0][0], r[-1][0]], at=[round(r[len(r) // 2][1], 1), round(r[len(r) // 2][2], 1)],
                 metres=round(sum(math.hypot(q[1] - p[1], q[2] - p[2]) for p, q in zip(r, r[1:])), 1),
                 deep=round(max(p[3] for p in r), 2)) for r in joined])
    return out


def spots(site, depths):
    """물건, 관찰 지점, 전투터마다 땅과 물. 물건과 지점은 [땅, 적은 높이 - 땅, 깊이마다 (잠긴 깊이, 가장 가까운 물까지)]."""
    lands = [Land(site, d) for d in depths]
    away = [distance_transform_edt(~land.wet) * land.step for land in lands]
    out = dict(things={}, arenas={}, approaches={})
    things = {k: p['pos'] for k, p in site.info['props'].items() if 'pos' in p}
    for name, (x, y, z) in {**things, **site.info['beats']}.items():
        ground, water = site.height(x, z), {}
        for land, far in zip(lands, away):
            c = land.cell(x, z)
            water[f'{land.depth:.2f}'] = [round(float(land.up[c] - land.H[c]), 2) if land.wet[c] else 0.0, round(float(far[c]), 1)]
        out['things'][name] = dict(kind=site.info['props'].get(name, {}).get('kind', 'beat'), ground=round(ground, 2), above=round(y - ground, 2), water=water)
    for name, row in site.info['arenas'].items():
        x, _, z = row['pos']
        rows = {}
        for land, far in zip(lands, away):
            ring = np.hypot(land.X - x, land.Z - z) <= row['clear']
            rows[f'{land.depth:.2f}'] = dict(dry_m2=round(float((ring & land.dry).sum()) * land.step ** 2, 1), wet_m2=round(float((ring & land.wet).sum()) * land.step ** 2, 1),
                                             nearest_m=round(float(far[land.cell(x, z)]), 1))
        out['arenas'][name] = dict(clear=row['clear'], water=rows)
    # 차는 돌에서 표적까지의 줄. 전투터끼리 멀어 표적은 가장 가까운 차는 돌에 딸린다
    rocks = [k for k, p in site.info['props'].items() if p['kind'] == 'kickrock']
    for name, p in site.info['props'].items():
        if p['kind'] == 'dummy' and rocks:
            x1, _, z1 = things[name]
            feature = min(rocks, key=lambda k: math.hypot(things[k][0] - x1, things[k][2] - z1))
            x0, _, z0 = things[feature]
            out['approaches'][f'{feature} → {name}'] = {f'{land.depth:.2f}': round(float(min(far[land.cell(x0 + (x1 - x0) * t, z0 + (z1 - z0) * t)] for t in np.linspace(0, 1, 41))), 1)
                                                for land, far in zip(lands, away)}
    return out


def chart(site, goals, depth, out, crop, scale, names, title):
    """정북 평면에 젖은 땅과 마른 길, 건너는 자리를 그린다."""
    from cut import AXIS, BLUE, INK, ORANGE, PAPER, S, SOFT, Pen, legend, shade
    from PIL import Image
    land = Land(site, depth)
    x0, z0, x1, z1 = crop
    pen = Pen((x1 - x0) * scale + 56, (z1 - z0) * scale + 116)
    left, top = 28, 88
    base = np.asarray(shade(site, crop, scale)).astype(float)
    n, m = base.shape[1], base.shape[0]
    xs, zs = (np.arange(n) + 0.5) / scale / S + x0, (np.arange(m) + 0.5) / scale / S + z0
    k = np.clip(((zs - land.z0) / land.step).astype(int), 0, land.H.shape[0] - 1)
    i = np.clip(((xs - land.x0) / land.step).astype(int), 0, land.H.shape[1] - 1)
    wet, rock = land.wet[np.ix_(k, i)], land.rock[np.ix_(k, i)]
    base[wet] = base[wet] * 0.15 + np.array(BLUE) * 0.85
    base[rock] = (60, 60, 60)
    pen.im.paste(Image.fromarray(np.clip(base, 0, 255).astype(np.uint8)), (left * S, top * S))
    pen.text(left, 14, title, 18, INK, True)
    legend(pen, left, 46, [('fill', BLUE, f'젖는 땅(골바닥에서 {depth:g} m)'), ('thick', ORANGE, '마른 길'), ('line', INK, '물을 건너는 길'), ('rock', (60, 60, 60), '큰 바위')])

    def at(x, z):
        return left + (x - x0) * scale, top + (z - z0) * scale
    marks = []
    spots = {name: land.stand(*p) for name, p in goals['at'].items()}
    for a, b in goals['legs']:
        if names and f'{a} → {b}' not in names or spots[a] is None or spots[b] is None:
            continue
        wide, _ = land.neck(spots[a], spots[b])
        path = land.path(spots[a], spots[b], min(wide / 2 * 0.98, 0.8) - 1e-6) if wide > 0 else [c for c, _ in land.cross(spots[a], spots[b]) or []]
        if not path:
            continue
        pts = [at(*land.spot(c)) for c in path[::3] + path[-1:]]
        pen.line(pts, ORANGE if wide > 0 else INK, 3 if wide > 0 else 1.5)
        marks += [] if wide > 0 else fords(land, land.cross(spots[a], spots[b]))
    for name, p in goals['at'].items():
        if x0 <= p[0] <= x1 and z0 <= p[1] <= z1:
            x, y = at(*p)
            pen.dot(x, y, 4, INK)
            pen.text(x + 9, y, name, 12, INK, False, 'lm', PAPER)
    for x, z, metres, deep in marks:
        if x0 <= x <= x1 and z0 <= z <= z1:
            px, py = at(x, z)
            pen.dot(px, py, 5, PAPER, INK)
    pen.line([(left, top), (left + (x1 - x0) * scale, top), (left + (x1 - x0) * scale, top + (z1 - z0) * scale), (left, top + (z1 - z0) * scale), (left, top)], AXIS, 1)
    pen.line([(left + 14, top + (z1 - z0) * scale - 14), (left + 14 + 50 * scale, top + (z1 - z0) * scale - 14)], INK, 2)
    pen.text(left + 14 + 25 * scale, top + (z1 - z0) * scale - 18, '50 m', 12, INK, False, 'md', PAPER)
    pen.text(left + (x1 - x0) * scale - 18, top + 14, '북 ↑', 12, SOFT, True, 'ra', PAPER)
    pen.save(out)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['join', 'over', 'walk', 'spots', 'plan'])
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--goals', type=Path)
    p.add_argument('--depth', type=float, nargs='+', default=[0.2, 0.25])
    p.add_argument('--runs', type=Path, nargs='+', default=[], help='walk에서 읽을 replay.py의 결과 폴더')
    p.add_argument('--crop', type=float, nargs=4)
    p.add_argument('--scale', type=float, default=2.0)
    p.add_argument('--legs', nargs='+', default=[], help='plan에서 그릴 구간. 비우면 모두')
    p.add_argument('--title', default='')
    p.add_argument('--png', type=Path)
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    site = Site(a.out, a.map)
    goals = json.loads(a.goals.read_text()) if a.goals else None
    if a.what == 'join':
        book = join(site, goals, a.depth)
        report(book)
    elif a.what == 'over':
        book = {f'{d:.2f}': soaked(Land(site, d)) for d in a.depth}
        for d, rows in book.items():
            print(f'수면 깊이 {d} m')
            for key, runs in rows.items():
                print(f'  {key}: ' + ', '.join(f'{r[0]}~{r[1]} m ({r[2]}, {r[3]}) 깊이 {r[4]}' for r in runs))
    elif a.what == 'spots':
        book = spots(site, a.depth)
        for name, r in book['things'].items():
            print(f'{name:11} {r["kind"]:9} 땅 {r["ground"]:7.2f} 적은 높이 {r["above"]:+.2f} | '
                  + ', '.join(f'{d}: ' + (f'잠김 {w[0]}' if w[0] else f'마름, 물까지 {w[1]}') for d, w in r['water'].items()))
        for name, r in book['arenas'].items():
            print(name, f'반지름 {r["clear"]} m', r['water'])
        for name, r in book['approaches'].items():
            print(name, '줄에서 물까지', r)
    elif a.what == 'walk':
        book = {}
        for folder in a.runs:
            book[folder.name] = tread(site, folder, a.depth)
            for depth, r in book[folder.name].items():
                print(f'{folder.name} 깊이 {depth}: {r["ticks"]}틱 가운데 {r["wet_ticks"]}틱, 마른 {r["dry_m"]} m 젖은 {r["wet_m"]} m, 젖은 구간 {len(r["runs"])}')
                for w in r['runs']:
                    print(f'    {w["ticks"][0]}~{w["ticks"][1]}틱 ({w["at"][0]}, {w["at"][1]}) {w["metres"]} m 깊이 {w["deep"]}')
    else:
        x0, z0, wide, tall = site.info['bounds']
        chart(site, goals, a.depth[0], a.png, a.crop or [x0, z0, x0 + wide, z0 + tall], a.scale, a.legs, a.title)
        return
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
