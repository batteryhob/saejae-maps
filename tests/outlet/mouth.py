"""남쪽 어귀에서 물은 지나고 몸은 못 지나는지, 게임이 연 맵의 실제 충돌로 잰다.

물길은 지면과 암반으로 재고 캡슐은 실제 플레이어의 충돌 마스크로 잰다. 이동 경계는 물을 막지 않는다.
  수면      골바닥 + 수심. 하류로 갈수록 높아지지 않는다
  젖는 폭   맨땅이 수면보다 낮은 폭
  통과 폭   그 가운데 바위 속이 아니고, 북쪽 끝에서 남쪽 끝까지 이어진 폭
  몸 고개   그 크기의 캡슐이 북쪽에서 남쪽으로 넘으려면 발이 올라야 하는 가장 낮은 고도. 뛰는 높이는 보지 않는다
--need를 주면 어느 수심에서든 통과 폭이 그 비율보다 좁거나, 몸이 --lift보다 낮은 고개로 지나면 종료값이 1이다. 마지막 판만 따진다.

python3 -B tests/river/run.py tests/outlet/mouth.py --source 기준=GAME --source 이번=. --out OUT
"""
import argparse
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile

import numpy as np
from scipy.ndimage import label

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE.parent / 'river'))
from cut import AXIS, BLUE, GRID, INK, PAPER, SOFT, Pen, legend  # noqa: E402
from quick import clone  # noqa: E402

JOB = {'map': 'd', 'columns': [86.0, 260.0, 107.0, 280.0, 0.1],
       'bodies': {'box': [88.5, 4.4, 265.0, 104.5, 13.4, 276.6], 'step': 0.1, 'sizes': [[0.35, 1.8], [0.28, 1.5]]}}
CHANNEL = (92.0, 100.5)  # 골바닥을 찾는 x
SPAN = (262.0, 276.0)  # 폭을 재는 z
DEPTHS = (0.05, 0.2, 0.25, 0.35, 0.6)
START_Y = 5.77  # 출발점의 고도. 그림의 고도는 여기서 잰다
ROCK, LAND, SHUT = (70, 70, 70), (228, 226, 222), (232, 120, 104)


def ask(source, job, timeout=1800):
    with tempfile.TemporaryDirectory(prefix='outlet-mouth-') as name:
        root = Path(name)
        clone(source, root / 'game')
        path = root / 'job.json'
        path.write_text(json.dumps(job))
        env = dict(os.environ, HOME=str(root / 'home'), XDG_DATA_HOME=str(root / 'home/data'), XDG_CACHE_HOME=str(root / 'home/cache'),
                   XDG_CONFIG_HOME=str(root / 'home/config'), MOUTH=str(path))
        (root / 'home').mkdir()
        done = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(root / 'game'), '--script', str(HERE / 'mouth.gd'), '--', '--stage=2'],
                              env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        if done.returncode or 'MOUTH_DONE' not in done.stdout or 'ERROR' in done.stdout:
            raise SystemExit(done.stdout[-3000:])
        return [json.loads(line) for line in Path(str(path) + '.out').read_text().splitlines()]


class Mouth:
    def __init__(self, rows):
        got = rows[0]
        self.step = got['columns'][4]
        self.xs = got['columns'][0] + np.arange(got['wide']) * self.step
        self.zs = got['columns'][1] + np.arange(got['tall']) * self.step
        shape = (got['tall'], got['wide'])
        self.ground = np.array(got['ground']).reshape(shape)
        self.tops = [sorted(y for y, _ in col) for col in got['tops']]
        self.unders = [sorted(y for y, _ in col) for col in got['unders']]
        self.odd = [n for n, (a, b) in enumerate(zip(self.unders, self.tops)) if len(a) != len(b)]
        for n in self.odd:  # 옆면을 스친 레이. 바로 옆 칸으로 메운다
            self.tops[n], self.unders[n] = self.tops[n - 1], self.unders[n - 1]
        self.ids = sorted({i for col in got['tops'] for _, i in col})
        self.bodies = rows[1:]
        m = (self.xs >= CHANNEL[0]) & (self.xs <= CHANNEL[1])
        self.line = np.argmin(np.where(m, self.ground, np.inf), axis=1)  # z마다 골바닥의 칸
        self.bed = self.ground[np.arange(len(self.zs)), self.line]

    def spans(self, k, i):
        """이 자리에서 바위가 차지하는 [아래, 위]들. 겹친 바위는 합친다."""
        n = k * len(self.xs) + i
        out, open_ = [], 0
        for y, step in sorted([(y, 1) for y in self.unders[n]] + [(y, -1) for y in self.tops[n]]):
            if open_ == 0 and step > 0:
                out.append([y, None])
            open_ += step
            if open_ == 0 and out:
                out[-1][1] = y
        return [(a, b if b is not None else math.inf) for a, b in out]

    def inside(self, level):
        """z마다의 고도 level에서 바위 속인 칸"""
        out = np.zeros(self.ground.shape, bool)
        for n, (under, top) in enumerate(zip(self.unders, self.tops)):
            if under or top:
                y = level[n // len(self.xs)]
                out[n // len(self.xs), n % len(self.xs)] = sum(v <= y for v in under) > sum(v < y for v in top)
        return out

    def level(self, depth):
        return np.maximum.accumulate((self.bed + depth)[::-1])[::-1]

    def water(self, depth):
        up = self.level(depth)
        bare = self.ground < up[:, None]
        names, _ = label(bare)
        bare &= names == names[np.arange(len(self.zs)), self.line][:, None]  # 골과 이어진 자리만
        rock = self.inside(up)
        wet = bare & ~rock
        names, _ = label(wet)
        m = (self.zs >= SPAN[0] - 1e-6) & (self.zs <= SPAN[1] + 1e-6)
        first, last = np.flatnonzero(m)[[0, -1]]
        both = (set(names[first]) & set(names[last])) - {0}
        through = np.isin(names, list(both)) & wet
        room = []  # 지나는 물 위로 바위 밑면까지 빈 높이. z마다 가장 트인 자리
        for k in np.flatnonzero(m):
            free = [min((a for a, _ in self.spans(k, i) if a > up[k]), default=math.inf) - up[k] for i in np.flatnonzero(through[k])]
            room.append(max(free) if free else 0.0)
        wide, passed, left = (part[m].sum(1) * self.step for part in (bare, through, wet))
        thin = int(np.argmin(left if not both else passed))  # 이어진 물이 없으면 바위가 폭을 가장 많이 뺏은 자리
        shut = self.zs[np.flatnonzero(m)[left <= 1e-9]]
        k = np.flatnonzero(m)[thin]
        return dict(depth=depth, up=up, bare=bare, rock=rock, wet=wet, through=through, row=dict(
            depth=depth, wet_min=round(float(wide.min()), 1), pass_min=round(float(passed.min()), 1), pass_z=round(float(self.zs[k]), 1),
            wet_there=round(float(wide[thin]), 1), level=round(float(up[k]), 3), share_min=round(float((passed / np.maximum(wide, 1e-9)).min()), 3),
            shut=[round(float(shut.min()), 1), round(float(shut.max()), 1)] if len(shut) else None,
            room_min=None if min(room) == math.inf else round(float(min(room)), 2)))

    def saddle(self, body, start=266.0, end=276.0):
        """발이 이 고도까지 오르면 북쪽 바닥에서 남쪽 바닥으로 이어진다. 상자 안에서 이어지지 않으면 None"""
        nx, ny, nz = body['counts']
        free = (np.frombuffer(body['free'].encode(), np.uint8) == 49).reshape(ny, nz, nx)
        x0, y0, z0 = body['box'][:3]
        k0, i0 = round((z0 - self.zs[0]) / self.step), round((x0 - self.xs[0]) / self.step)
        feet = y0 + np.arange(ny) * body['step']
        free = free & (feet[:, None, None] >= self.ground[k0:k0 + nz, i0:i0 + nx][None])  # 땅은 껍질뿐이라 땅속도 비었다고 나온다
        ks, ke = round((start - z0) / body['step']), round((end - z0) / body['step'])
        box = np.ones((3, 3, 3), bool)
        for top in range(ny):
            names, _ = label(free[:top + 1], box)
            if (set(np.unique(names[:, ks])) & set(np.unique(names[:, ke]))) - {0}:
                return round(y0 + top * body['step'], 1)
        return None


def report(name, mouth):
    rows = [mouth.water(d)['row'] for d in DEPTHS]
    lifts = {f"{b['body'][0]:g}×{b['body'][1]:g}": mouth.saddle(b) for b in mouth.bodies}
    print(f'{name}  바위 {mouth.ids}, 훑은 칸 {len(mouth.tops)}, 옆 칸으로 메운 칸 {len(mouth.odd)}')
    for r in rows:
        room = '바위 없음' if r['room_min'] is None else f"{r['room_min']:.2f} m"
        print(f"   수심 {r['depth'] * 100:3.0f} cm  통과 폭 {r['pass_min']:.1f} m (z {r['pass_z']}, 수면 {r['level']:.3f}, 맨땅에서 젖는 폭 {r['wet_there']:.1f} m),"
              f" 지나는 비율 {r['share_min'] * 100:.0f} % 이상, 물 위로 빈 높이 {room}" + (f", 다 막힌 z {r['shut'][0]}~{r['shut'][1]}" if r['shut'] else ''))
    for size, y in lifts.items():
        print(f'   캡슐 {size} m의 고개 {y if y is not None else "검사 범위 내 통과 불가"} (골바닥 {mouth.bed[np.argmin(abs(mouth.zs - 271))]:.2f})')
    return dict(ids=mouth.ids, water=rows, lift=lifts)


def draw(found, out, depth, cut_z):
    """판마다 한 줄기. 위에서 본 수면 높이의 평면, 가로 단면, 골을 따른 종단"""
    s, gap, left0 = 27.0, 58, 56
    x0, x1, z0, z1, low, high = 88.0, 105.0, 262.0, 279.0, -4.0, 7.0
    wide, tall, deep = (x1 - x0) * s, (z1 - z0) * s, (high - low) * s
    pen = Pen(left0 + len(found) * (wide + gap), 96 + tall + 2 * (deep + 78) + 20)
    pen.text(28, 14, f'남쪽 어귀. 수면 높이로 자른 평면과 두 단면 (수심 {depth * 100:.0f} cm)', 18, INK, True)
    legend(pen, 28, 44, [('fill', BLUE, '끝까지 지나는 물'), ('fill', SHUT, '바위에 막힌 물'), ('fill', ROCK, '수면 높이의 바위'), ('dash', INK, '그 위로 뻗은 바위'),
                         ('fill', LAND, '맨땅')])
    for n, (name, mouth) in enumerate(found):
        w, left, top = mouth.water(depth), left0 + n * (wide + gap), 104
        xs, zs, h = mouth.xs, mouth.zs, mouth.step

        def at(x, z):
            return left + (x - x0) * s, top + (z - z0) * s
        pen.text(left, top - 26, name, 15, INK, True)
        pen.poly([(left, top), (left + wide, top), (left + wide, top + tall), (left, top + tall)], LAND)
        roof = np.array([bool(c) for c in mouth.tops]).reshape(mouth.ground.shape)
        slope = np.hypot(*np.gradient(mouth.ground, h)) > math.tan(math.radians(40))
        ks, is_ = np.flatnonzero((zs >= z0 - 1e-6) & (zs < z1 - 1e-6)), np.flatnonzero((xs >= x0 - 1e-6) & (xs < x1 - 1e-6))
        for k in ks:
            for i in is_:
                color = ROCK if w['rock'][k, i] and mouth.ground[k, i] < w['up'][k] + 2 and max(b for _, b in mouth.spans(k, i)) > mouth.ground[k, i] else None
                color = BLUE if w['through'][k, i] else SHUT if w['wet'][k, i] else color or ((208, 205, 199) if slope[k, i] else None)
                if color:
                    a, b = at(xs[i], zs[k])
                    pen.poly([(a, b), (a + h * s, b), (a + h * s, b + h * s), (a, b + h * s)], color)
        over = roof & (np.array([max(c) if c else -99.0 for c in mouth.tops]).reshape(mouth.ground.shape) > mouth.ground)
        for k in ks:
            for i in is_:
                for dk, di, p, q in ((0, 1, (h, 0), (h, h)), (1, 0, (0, h), (h, h))):
                    if k + dk < len(zs) and i + di < len(xs) and over[k, i] != over[k + dk, i + di] and (k + i) % 4 < 2:
                        pen.line([at(xs[i] + p[0], zs[k] + p[1]), at(xs[i] + q[0], zs[k] + q[1])], INK, 1.5)
        pen.line([at(x0, z0), at(x1, z0), at(x1, z1), at(x0, z1), at(x0, z0)], AXIS, 1)
        for z in range(int(z0), int(z1) + 1, 4):
            pen.text(left - 6, at(x0, z)[1], f'z {z}' if z == int(z0) else f'{z}', 12, SOFT, False, 'rm')
        for x in range(int(x0), int(x1) + 1, 4):
            pen.text(at(x, z0)[0], top + tall + 5, f'x {x}' if x == int(x0) else f'{x}', 12, SOFT, False, 'ma')
        pen.line([at(x0, cut_z), at(x1, cut_z)], INK, 1, (6, 4))
        pen.text(left + wide - 4, at(x0, cut_z)[1] - 3, '가로 단면', 12, INK, False, 'rd', PAPER)
        pen.line([at(x1 - 0.7, z0 + 2.2), at(x1 - 0.7, z0 + 0.9)], INK, 2)
        pen.poly([(at(x1 - 0.7, 0)[0] - 5, at(0, z0 + 1.1)[1]), (at(x1 - 0.7, 0)[0] + 5, at(0, z0 + 1.1)[1]), (at(x1 - 0.7, 0)[0], at(0, z0 + 0.6)[1])], INK)
        pen.text(at(x1 - 0.7, 0)[0], at(0, z0 + 2.3)[1], '북', 12, INK, True, 'ma')
        k = int(np.argmin(abs(zs - cut_z)))
        across = [(float(xs[i]), float(mouth.ground[k, i]), mouth.spans(k, i), float(w['up'][k]), bool(w['wet'][k, i]), bool(w['through'][k, i])) for i in range(len(xs))]
        along = [(float(zs[j]), float(mouth.ground[j, mouth.line[j]]), mouth.spans(j, mouth.line[j]), float(w['up'][j]), bool(w['wet'][j, mouth.line[j]]),
                  bool(w['through'][j, mouth.line[j]])) for j in range(len(zs))]
        for m, (rows, a0, a1, title, ends) in enumerate(((across, x0, x1, f'가로 단면 z {cut_z:g} (남쪽을 등지고 북쪽을 본 모양)', ('서', '동')),
                                                         (along, z0, z1, '골바닥을 따라 자른 종단', ('북', '남')))):
            base = top + tall + 56 + m * (deep + 78)

            def on(a, y):
                return left + (a - a0) * s, base + deep - (min(max(y - START_Y, low), high) - low) * s
            pen.text(left, base - 24, title, 13, INK, True)
            rows = [r for r in rows if a0 - 1e-6 <= r[0] <= a1 + 1e-6]
            for v in range(int(low), int(high) + 1, 2):
                pen.line([on(a0, START_Y + v), on(a1, START_Y + v)], GRID, 1)
                pen.text(left - 8, on(a0, START_Y + v)[1], f'+{v}' if v > 0 else str(v), 12, SOFT, False, 'rm')
            for a, g, rock, up, wet, through in rows:
                p = on(a, g)
                if wet:
                    q = on(a, up)
                    pen.poly([(p[0], q[1]), (p[0] + h * s, q[1]), (p[0] + h * s, p[1]), (p[0], p[1])], BLUE if through else SHUT)
                for y0, y1 in rock:
                    if y1 > g:
                        q, r = on(a, y1), on(a, max(y0, g))
                        pen.poly([(q[0], q[1]), (q[0] + h * s, q[1]), (r[0] + h * s, r[1]), (r[0], r[1])], ROCK)
                pen.poly([(p[0], p[1]), (p[0] + h * s, p[1]), (p[0] + h * s, base + deep), (p[0], base + deep)], LAND)
            pen.line([on(r[0], r[1]) for r in rows if r[1] - START_Y <= high], INK, 2)
            # 사람의 크기. 골바닥에 세운 캡슐이다
            foot = min(rows, key=lambda r: r[1]) if m == 0 else min(rows, key=lambda r: abs(r[0] - 266.0))
            (a, y), r = on(foot[0], foot[1]), 0.35 * s
            body = [(a - r, y - r), (a - r, y - 1.8 * s + r)] + [(a - r * math.cos(t), y - 1.8 * s + r - r * math.sin(t)) for t in np.linspace(0, math.pi, 13)] + \
                [(a + r, y - r)] + [(a + r * math.cos(t), y - r + r * math.sin(t)) for t in np.linspace(0, math.pi, 13)]
            pen.line(body, (244, 115, 48), 2)
            pen.text(a, y + 8, '사람 1.8 m', 12, (190, 78, 20), False, 'ma')  # 바위에 겹치지 않게 발밑의 땅에 쓴다
            pen.text(left, base + deep + 6, ends[0], 12, SOFT, True, 'la')
            pen.text(left + wide, base + deep + 6, ends[1], 12, SOFT, True, 'ra')
    pen.save(out)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--source', action='append', required=True, metavar='이름=폴더')
    p.add_argument('--out', type=Path, required=True, help='숫자와 그림을 둘 폴더')
    p.add_argument('--depth', type=float, default=0.2, help='그림의 수심')
    p.add_argument('--cut', type=float, default=271.0, help='가로 단면의 z')
    p.add_argument('--need', type=float, help='젖는 폭 가운데 지나야 하는 비율')
    p.add_argument('--lift', type=float, default=8.9, help='몸의 고개가 이보다 낮으면 떨어진다')
    p.add_argument('--again', action='store_true', help='앞서 잰 원자료로 숫자와 그림만 다시 낸다')
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    found, book = [], {}
    for text in a.source:
        name, folder = text.split('=', 1)
        raw = a.out / f'{name}.jsonl'
        if not a.again:
            rows = ask(Path(folder).resolve(), JOB)
            raw.write_text(''.join(json.dumps(r) + '\n' for r in rows))
        found.append((name, Mouth([json.loads(line) for line in raw.read_text().splitlines()])))
        book[name] = report(*found[-1])
    (a.out / 'mouth.json').write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')
    draw(found, a.out / 'mouth.png', a.depth, a.cut)
    last = book[found[-1][0]]
    if a.need:
        bad = [r for r in last['water'] if r['share_min'] < a.need] + [k for k, y in last['lift'].items() if y is not None and y < a.lift]
        print('막힘이나 낮은 고개', bad if bad else '없음')
        raise SystemExit(1 if bad else 0)


if __name__ == '__main__':
    main()
