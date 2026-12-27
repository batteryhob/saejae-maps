"""평면과 높이 단면을 그린다. quick.py가 남긴 격자만 읽고 전후를 같은 자로 견준다.

plan     정북 평면. 예상 수면(파랑), 마른 길의 가운데 선(주황), 단면선, 큰 바위
cut      단면선마다 한 칸. 이전 지면은 회색, 이번 지면은 먹색, 예상 수면은 파랑, 마른 길은 주황
long     물길을 따라 자른 종단. 물길 바닥과 곁의 길을 한 칸에 놓는다

고도는 게임 화면의 '출발점 기준 +N m'와 같다. 수면은 water.py의 규칙(골바닥에서 0.2 m)으로 놓은 예상값이다.

../river/tests/river/cut.py에서 가져왔다. 재는 법은 그대로이고 그리는 법 셋만 고쳤다. 물길로 적힌 바닥은 마른 길로 긋지 않는다.
시작점이 없는 B와 C는 데이터의 고도를 쓴다. 물이 갇힌 뒤 넘칠 턱까지 건너뛴 가정선은 긋지 않는다.

python3 -B tests/ridge/run.py tests/ridge/cut.py plan --spec tests/ridge/cuts/a-water.json --out OUT.png --survey 기준=DIR --survey 이번=DIR
"""
import argparse
import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
from quick import face  # noqa: E402
from water import DEPTH, FINE, WALK, Site  # noqa: E402
from sight import grid_height  # noqa: E402

INK, SOFT, GRID, AXIS, PAPER = (25, 25, 25), (102, 102, 102), (231, 231, 231), (194, 194, 194), (255, 255, 255)
BLUE, ORANGE = (37, 125, 224), (244, 115, 48)
OLD = [(150, 150, 150), (190, 190, 190)]
S = 2  # 두 배로 그려 줄인다


class Pen:
    """두 배 크기의 종이. 좌표와 굵기는 줄인 뒤의 px로 준다."""

    def __init__(self, wide, tall):
        self.size = (round(wide), round(tall))
        self.im = Image.new('RGB', (self.size[0] * S, self.size[1] * S), PAPER)
        self.d = ImageDraw.Draw(self.im)

    def line(self, pts, fill, width=1.5, dash=None):
        pts = [(x * S, y * S) for x, y in pts]
        w = max(1, round(width * S))
        if not dash:
            self.d.line(pts, fill=fill, width=w, joint='curve')
            return
        on, off, left, draw = dash[0] * S, dash[1] * S, dash[0] * S, True
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            long, at = math.hypot(bx - ax, by - ay), 0.0
            while at < long:
                step = min(left, long - at)
                if draw:
                    self.d.line([(ax + (bx - ax) * at / long, ay + (by - ay) * at / long),
                                 (ax + (bx - ax) * (at + step) / long, ay + (by - ay) * (at + step) / long)], fill=fill, width=w)
                at, left = at + step, left - step
                if left <= 1e-6:
                    draw = not draw
                    left = on if draw else off

    def poly(self, pts, fill=None, outline=None):
        self.d.polygon([(x * S, y * S) for x, y in pts], fill=fill, outline=outline)

    def dot(self, x, y, r, fill, ring=PAPER):
        if ring:
            self.d.ellipse([(x - r - 1.5) * S, (y - r - 1.5) * S, (x + r + 1.5) * S, (y + r + 1.5) * S], fill=ring)
        self.d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=fill)

    def text(self, x, y, text, size=13, fill=INK, bold=False, anchor='la', back=None):
        font = face(size * S, bold)
        if back:
            box = self.d.textbbox((x * S, y * S), text, font=font, anchor=anchor)
            self.d.rectangle([box[0] - 3 * S, box[1] - 2 * S, box[2] + 3 * S, box[3] + 2 * S], fill=back)
        self.d.text((x * S, y * S), text, font=font, fill=fill, anchor=anchor)

    def wide(self, text, size=13, bold=False):
        return self.d.textlength(text, font=face(size * S, bold)) / S

    def save(self, path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.im.resize(self.size, Image.LANCZOS).save(path)
        print(path)


class Water:
    """맵 한 장의 예상 수면. 물길마다 1 m 간격의 단면과 물가를 재어 둔다."""

    def __init__(self, site, depth=DEPTH):
        self.site, self.rows = site, {}
        for key in site.streams:
            self.rows[key] = []
            for s, b, up in site.surface(key, depth):
                left, _, right, _ = site.shore(s, b, up)
                # 휘는 자리에서는 가로선이 제 물길의 다른 굽이까지 닿는다. 바닥 폭에서 1.2 m까지만 센다
                self.rows[key].append((s, b, up, min(left, s[6] + 1.2), max(right, -s[7] - 1.2)))

    def at(self, x, z, y):
        """이 자리가 젖으면 (수면, 물길)."""
        best = None
        for key, rows in self.rows.items():
            s, b, up, left, right = min(rows, key=lambda r: (r[0][1] - x) ** 2 + (r[0][3] - z) ** 2)
            dx, dz = x - s[1], z - s[3]
            side, ahead = dx * s[4] + dz * s[5], -dx * s[5] + dz * s[4]
            end = s is rows[0][0] or s is rows[-1][0]
            if abs(ahead) > (1.0 if not end else math.sqrt(max(0.0, max(s[6], s[7]) ** 2 - side * side))):
                continue
            if right <= side <= left and y < up and (best is None or up > best[0]):
                best = (up, key)
        return best

    def outline(self, key):
        """평면에 그릴 테두리. 양 끝은 바닥처럼 반원이다."""
        rows = self.rows[key]
        left = [(s[1] + s[4] * a, s[3] + s[5] * a) for s, _, _, a, _ in rows]
        right = [(s[1] + s[4] * b, s[3] + s[5] * b) for s, _, _, _, b in rows]

        def cap(row, sign):
            s, _, _, a, b = row
            r, m = (a - b) / 2, (a + b) / 2
            c = (s[1] + s[4] * m, s[3] + s[5] * m)
            ahead = (-s[5] * sign, s[4] * sign)
            return [(c[0] + r * (math.cos(t) * s[4] * sign + math.sin(t) * ahead[0]),
                     c[1] + r * (math.cos(t) * s[5] * sign + math.sin(t) * ahead[1])) for t in (math.pi * k / 10 for k in range(11))]
        return left + cap(rows[-1], 1) + right[::-1] + cap(rows[0], -1)


def dry(site, x, z):
    """이 자리를 품은 마른 길(물길이 아닌 바닥)."""
    return [k for k in site.on(x, z) if site.floors[k]['kind'] != 'stream']


def start_y(site):
    """화면의 '출발점 기준'에서 0인 고도. 시작점이 없는 B와 C는 데이터의 고도를 그대로 쓴다."""
    return next((p['pos'][1] for p in site.info['props'].values() if p['kind'] == 'start'), 0.0)


def ticks(lo, hi, want):
    step = min((s for s in (1, 2, 5, 10, 20, 25, 50, 100, 200) if (hi - lo) / s <= want), default=200)
    return [v for v in range(math.ceil(lo / step) * step, math.floor(hi) + 1, step)]


def shade(site, crop, scale):
    """회색 음영과 등고선."""
    x0, z0, x1, z1 = crop
    n, m = round((x1 - x0) * scale * S), round((z1 - z0) * scale * S)
    xs, zs = np.meshgrid((np.arange(n) + 0.5) / scale / S + x0, (np.arange(m) + 0.5) / scale / S + z0)
    H = grid_height(site, xs, zs)
    gx, gz = np.gradient(H, 1 / scale / S, axis=1), np.gradient(H, 1 / scale / S, axis=0)
    normal = np.stack([-gx, np.ones_like(H), -gz], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    sun = np.array([-0.5, 0.75, -0.45])
    light = np.clip(normal @ (sun / np.linalg.norm(sun)), 0, 1)
    flat = np.hypot(gx, gz) <= math.tan(math.radians(40))
    img = np.where(flat, 238.0, 205.0) * (0.55 + 0.45 * light)
    y0 = start_y(site)
    for step, dark in ((5, 0.86), (20, 0.62)):
        band = np.floor((H - y0) / step)
        edge = np.zeros(H.shape, bool)
        edge[:, 1:] |= band[:, 1:] != band[:, :-1]
        edge[1:, :] |= band[1:, :] != band[:-1, :]
        img[edge] *= dark
    return Image.fromarray(np.repeat(np.clip(img, 0, 255)[..., None], 3, -1).astype(np.uint8))


def draw_plan(pen, site, water, left, top, spec, name, sections=True):
    x0, z0, x1, z1 = spec['crop']
    scale = spec.get('scale', 5)
    base = shade(site, spec['crop'], scale).convert('RGBA')
    over = Image.new('RGBA', base.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(over)

    def on(x, z):
        return ((x - x0) * scale * S, (z - z0) * scale * S)
    for key in site.streams:
        d.polygon([on(*p) for p in water.outline(key)], fill=(*BLUE, 205))
    base = Image.alpha_composite(base, over).convert('RGB')
    pen.im.paste(base, (round(left * S), round(top * S)))

    def at(x, z):
        return (left + (x - x0) * scale, top + (z - z0) * scale)

    def inside(x, z):
        return x0 <= x <= x1 and z0 <= z <= z1
    for key in spec.get('paths', []):
        if key in site.floors and site.floors[key]['kind'] != 'stream':  # 물길로 적힌 바닥은 마른 길로 그리지 않는다
            run = []
            for s in site.stations(key):
                if inside(s[1], s[3]):
                    run.append(at(s[1], s[3]))
                elif len(run) > 1:
                    pen.line(run, ORANGE, 2.5)
                    run = []
            if len(run) > 1:
                pen.line(run, ORANGE, 2.5)
    for row in site.info['solids'].values():
        for x, y, z, yaw in row['at']:
            if inside(x, z):
                c, s_ = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
                a, b = row['size'][0] / 2, row['size'][2] / 2
                pen.poly([at(x + a * math.cos(t) * c + b * math.sin(t) * s_, z - a * math.cos(t) * s_ + b * math.sin(t) * c)
                          for t in (math.tau * k / 20 for k in range(20))], fill=(60, 60, 60))
    for cut in spec.get('cuts', []) if sections else []:
        if not (inside(*cut['line'][:2]) and inside(*cut['line'][2:])):
            continue
        a, b = at(*cut['line'][:2]), at(*cut['line'][2:])
        pen.line([a, b], INK, 1.5, (6, 4))
        for p, tag in ((a, cut['id']), (b, cut['id'] + "'")):
            pen.dot(*p, 9, INK)
            pen.text(*p, tag, 11, PAPER, True, 'mm')
    for mark in spec.get('marks', []):
        if name in mark.get('on', [name]):
            p = at(*mark['at'])
            pen.dot(*p, 4, INK)
            dx, dy = mark.get('shift', [10, -8])
            pen.text(p[0] + dx, p[1] + dy, mark['text'], 12, INK, False, mark.get('anchor', 'lm'), PAPER)
    right, foot = left + (x1 - x0) * scale, top + (z1 - z0) * scale
    pen.line([(left, top), (right, top), (right, foot), (left, foot), (left, top)], AXIS, 1)
    pen.text(left, top - 24, name, 15, INK, True)
    pen.line([(right - 14 - 20 * scale, foot - 14), (right - 14, foot - 14)], INK, 2)
    pen.text(right - 14 - 10 * scale, foot - 18, '20 m', 12, INK, False, 'md', PAPER)
    pen.line([(right - 18, top + 40), (right - 18, top + 14)], INK, 2)
    pen.poly([(right - 23, top + 20), (right - 13, top + 20), (right - 18, top + 9)], INK)
    pen.text(right - 18, top + 44, '북', 12, INK, True, 'ma', PAPER)


def legend(pen, x, y, items):
    for kind, color, text in items:
        if kind == 'fill':
            pen.poly([(x, y + 3), (x + 18, y + 3), (x + 18, y + 13), (x, y + 13)], color)
        elif kind == 'dash':
            pen.line([(x, y + 8), (x + 20, y + 8)], color, 1.5, (4, 3))
        elif kind == 'rock':
            pen.poly([(x + 9 + 9 * math.cos(t), y + 8 + 5 * math.sin(t)) for t in (math.tau * k / 16 for k in range(16))], color)
        else:
            pen.line([(x, y + 8), (x + 20, y + 8)], color, 3 if kind == 'thick' else 2)
        pen.text(x + 25, y, text, 13, SOFT)
        x += 25 + pen.wide(text, 13) + 22


def plan(spec, sites, out):
    x0, z0, x1, z1 = spec['crop']
    scale, gap = spec.get('scale', 5), 28
    wide, tall = (x1 - x0) * scale, (z1 - z0) * scale
    columns = spec.get('columns', len(sites))
    lines = math.ceil(len(sites) / columns)
    pen = Pen(gap + columns * (wide + gap), 86 + lines * (tall + 48) + 12)
    pen.text(gap, 14, spec['title'], 18, INK, True)
    legend(pen, gap, 42, [('fill', BLUE, '예상 수면'), ('thick', ORANGE, '마른 길의 가운데'), ('rock', (60, 60, 60), '큰 바위'),
                          ('dash', INK, '단면 자리')])
    for n, (name, site, water) in enumerate(sites):
        draw_plan(pen, site, water, gap + (n % columns) * (wide + gap), 96 + (n // columns) * (tall + 48), spec, name)
    pen.save(out)


def section(site, water, line):
    """단면선 위의 표본 [(거리, x, z, 땅, 수면이나 None, 마른 길인가)]"""
    x0, z0, x1, z1 = line
    long = math.hypot(x1 - x0, z1 - z0)
    out = []
    for k in range(round(long / FINE) + 1):
        t = min(1.0, k * FINE / long)
        x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
        y = site.height(x, z)
        wet = water.at(x, z, y)
        out.append((long * t, x, z, y, wet[0] if wet else None, not wet and bool(dry(site, x, z))))
    return out


def pieces(rows, test):
    run, out = [], []
    for r in rows:
        if test(r):
            run.append(r)
        elif run:
            out.append(run)
            run = []
    return out + [run] if run else out


def cuts(spec, sites, out):
    """단면선마다 한 칸. 마지막 조사가 이번 지면이다."""
    wide, tall, gap = 560, 300, 64
    columns = spec.get('cut_columns', 2)
    rows = math.ceil(len(spec['cuts']) / columns)
    pen = Pen(gap + columns * (wide + gap), 92 + rows * (tall + 92) + 8)
    pen.text(28, 14, spec['cut_title'], 18, INK, True)
    items = [('dash' if k else 'line', OLD[k], name + ' 지면') for k, (name, _, _) in enumerate(sites[:-1])]
    legend(pen, 28, 44, items + [('line', INK, sites[-1][0] + ' 지면'), ('fill', BLUE, '예상 수면'), ('thick', ORANGE, '마른 길')])
    book = {}
    for n, cut in enumerate(spec['cuts']):
        left, top = gap + (n % columns) * (wide + gap), 122 + (n // columns) * (tall + 92)
        found = [(name, section(site, water, cut['line'])) for name, site, water in sites]
        y0 = start_y(sites[-1][1])
        near, far = cut.get('span', [0, found[-1][1][-1][0]])
        low, high = cut['range']
        w, h = wide / (far - near), tall / (high - low)

        def at(d, y):
            return left + (d - near) * w, top + tall - (min(max(y - y0, low - 1), high) - low) * h
        pen.text(left, top - 40, f"{cut['id']}  {cut['name']}", 15, INK, True)
        pen.text(left, top - 20, f"({cut['line'][0]:g}, {cut['line'][1]:g})에서 ({cut['line'][2]:g}, {cut['line'][3]:g})까지. 세로를 {h / w:.1f}배로 늘렸다", 12, SOFT)
        for v in ticks(low, high, 6):
            pen.line([(left, at(near, y0 + v)[1]), (left + wide, at(near, y0 + v)[1])], GRID, 1)
            pen.text(left - 8, at(near, y0 + v)[1], f'+{v}' if v > 0 else str(v), 12, SOFT, False, 'rm')
        for v in ticks(near, far, 8):
            pen.text(at(v, y0)[0], top + tall + 6, f'{v:g} m' if v == ticks(near, far, 8)[-1] else f'{v:g}', 12, SOFT, False, 'ma')
        pen.line([(left, top + tall), (left + wide, top + tall)], AXIS, 1)
        inside = [(name, [r for r in rows_ if near - 1e-6 <= r[0] <= far + 1e-6]) for name, rows_ in found]
        for k, (name, rows_) in enumerate(inside[:-1]):
            for run in pieces(rows_, lambda r: r[3] - y0 <= high):
                pen.line([at(r[0], r[3]) for r in run], OLD[k], 1.5, (5, 4) if k else None)
            for run in pieces(rows_, lambda r: r[4] is not None):
                if len(run) > 1:  # 이전 물은 면을 채우지 않고 수면 선만 긋는다
                    pen.line([at(r[0], r[4]) for r in run], (150, 190, 238), 1.5, (5, 4) if k else None)
        name, now = inside[-1]
        for run in pieces(now, lambda r: r[4] is not None):
            if len(run) > 1:
                pen.poly([at(r[0], r[4]) for r in run] + [at(r[0], r[3]) for r in run[::-1]], BLUE)
                a, b = at(run[0][0], run[0][4]), at(run[-1][0], run[-1][4])
                pen.line([a, b], BLUE, 2)
        for run in pieces(now, lambda r: r[3] - y0 <= high):
            pen.line([at(r[0], r[3]) for r in run], INK, 2)
        for run in pieces(now, lambda r: r[5]):
            if len(run) > 1:
                pen.line([(at(r[0], r[3])[0], at(r[0], r[3])[1] - 3) for r in run], ORANGE, 4)
        for note in cut.get('notes', []):
            x, y = at(note['at'][0], y0 + note['at'][1])
            dx, dy = note.get('shift', [0, -22])
            if note.get('leader', True):
                pen.line([(x, y), (x + dx, y + dy)], SOFT, 1)
            pen.text(x + dx, y + dy, note['text'], 12, INK, False, note.get('anchor', 'md'), PAPER)
        pen.text(left, top + tall + 24, cut.get('ends', ['북', '남'])[0], 12, SOFT, True, 'la')
        pen.text(left + wide, top + tall + 24, cut.get('ends', ['북', '남'])[1], 12, SOFT, True, 'ra')
        book[cut['id']] = {name: [[round(v, 2) if isinstance(v, float) else v for v in r] for r in rows_] for name, rows_ in found}
        for name, rows_ in inside:
            wet = pieces(rows_, lambda r: r[4] is not None)
            dry_ = pieces(rows_, lambda r: r[5])
            print(cut['id'], cut['name'], name,
                  '물 ' + (', '.join(f'{r[0][0]:.1f}~{r[-1][0]:.1f} m 수면 +{r[0][4] - y0:.2f}~+{r[-1][4] - y0:.2f}' for r in wet) or '없음'),
                  '| 마른 길 ' + (', '.join(f'{r[0][0]:.1f}~{r[-1][0]:.1f} m +{min(v[3] for v in r) - y0:.2f}~+{max(v[3] for v in r) - y0:.2f}' for r in dry_) or '없음'))
    pen.save(out)
    out.with_suffix('.json').write_text(json.dumps(book, ensure_ascii=False) + '\n')


def beside(site, rows, paths):
    """길의 가운데를 1 m마다 밟으며 가장 가까운 물의 자리와 견준다. [(물길을 따라 잰 자리, 길의 고도, 수면, x, z)]를 물길 차례로 준다."""
    out = []
    for key in paths:
        if key not in site.floors:
            continue
        run = []
        for p in site.stations(key):
            r = min(rows, key=lambda r: (r[1][1] - p[1]) ** 2 + (r[1][3] - p[3]) ** 2)
            if math.hypot(r[1][1] - p[1], r[1][3] - p[3]) <= 9.0:
                run.append((r[0], site.height(p[1], p[3]), r[3], p[1], p[3]))
            elif run:
                out.append(run)
                run = []
        out += [run] if run else []
    return [sorted(run) for run in out if len(run) > 1]


def long(spec, sites, out):
    """물길의 종단. 조사마다 두 칸이다. 위는 고도, 아래는 곁의 길이 수면보다 얼마나 높은지다."""
    import flow
    wide, tall, low_tall, gap = 1120, 200, 84, 64
    each = tall + low_tall + 116
    pen = Pen(gap + wide + 40, 96 + len(sites) * each + 6)
    pen.text(28, 14, spec['long_title'], 18, INK, True)
    legend(pen, 28, 44, [('line', BLUE, '예상 수면'), ('line', ORANGE, '곁의 길'), ('dash', INK, '물길이 끝난 뒤 놓은 물이 지나는 땅')])
    book = {}
    low, high = spec['long_range']
    reach = spec['long_reach']
    for n, (name, site, water) in enumerate(sites):
        left, top = gap, 122 + n * each
        y0 = start_y(site)

        def at(d, y):
            return left + d / reach * wide, top + tall - (min(max(y - y0, low), high) - low) * tall / (high - low)
        for v in ticks(low, high, 5):
            pen.line([(left, at(0, y0 + v)[1]), (left + wide, at(0, y0 + v)[1])], GRID, 1)
            pen.text(left - 8, at(0, y0 + v)[1], f'+{v}' if v > 0 else str(v), 12, SOFT, False, 'rm')
        pen.line([(left, top + tall), (left + wide, top + tall)], AXIS, 1)
        pen.text(left, top - 24, name, 15, INK, True)
        rows, run, chain = [], 0.0, [k for k in spec['chain'] if k in water.rows]
        for key in chain:
            cut_at = spec.get('chain_to', {}).get(key, math.inf)
            cut_from = spec.get('chain_from', {}).get(key, 0.0)
            for s, b, up, _, _ in water.rows[key]:
                if cut_from <= s[0] <= cut_at:
                    rows.append((run + s[0] - cut_from, s, b, up, key))
            run = rows[-1][0]
        pen.line([at(r[0], r[3]) for r in rows], BLUE, 2)
        near = beside(site, rows, spec['banks'])
        for piece in near:
            pen.line([at(r[0], r[1]) for r in piece], ORANGE, 2)
        # 아래 칸. 0보다 낮으면 길이 물에 잠긴다
        base, (under, over) = top + tall + 38, spec.get('bank_range', [-1, 2])

        def lift(d, v):
            return left + d / reach * wide, base + low_tall - (min(max(v, under), over) - under) * low_tall / (over - under)
        pen.text(left, base - 20, '곁의 길이 수면보다 높은 정도(m). 0 아래는 잠기는 길이다', 12, SOFT)
        for v in range(under, over + 1):
            pen.line([lift(0, v), lift(reach, v)], AXIS if v == 0 else GRID, 1)
            pen.text(left - 8, lift(0, v)[1], f'+{v}' if v > 0 else str(v), 12, SOFT, False, 'rm')
        for piece in near:
            pen.line([lift(r[0], r[1] - r[2]) for r in piece], ORANGE, 2)
        for v in ticks(0, reach, 9):
            pen.text(lift(v, 0)[0], base + low_tall + 6, f'{v:g} m' if v == ticks(0, reach, 9)[-1] else f'{v:g}', 12, SOFT, False, 'ma')
        last = rows[-1]
        tail = []
        if not any(site.edge(k, last[1][1], last[1][3]) <= 0.5 for k in site.streams if k not in chain):
            path_, _, _ = flow.spill(site.info, site.H, (last[1][1], last[1][3]))
            before, walked = None, last[0]
            for c, _ in path_:
                x, z = flow.spot(site.info, c)
                step = math.hypot(x - before[0], z - before[1]) if before else 0.0
                if step > 6.0:  # 막힌 물이 넘칠 턱으로 건너뛴 마지막 줄이다. 실제로 흐르는 땅이 아니다
                    break
                walked += step
                before = (x, z)
                if walked > reach or (walked > last[0] + 4 and any(site.edge(k, x, z) < 0 for k in site.streams if k not in chain)):
                    break
                tail.append((walked, float(site.H[c])))
            if len(tail) > 1:
                pen.line([at(*t) for t in tail], INK, 2, (6, 4))
            pen.dot(*at(last[0], last[3]), 4, INK)
        for part, place in (('long_notes', lambda d, v: at(d, y0 + v)), ('bank_notes', lift)):  # 위 칸과 아래 칸
            for note in spec.get(part, {}).get(name, []):
                x, y = place(*note['at'])
                dx, dy = note.get('shift', [0, -24])
                pen.line([(x, y), (x + dx, y + dy)], SOFT, 1)
                pen.text(x + dx, y + dy, note['text'], 12, INK, False, note.get('anchor', 'ld'), PAPER)
        gaps = [r[1] - r[2] for piece in near for r in piece]
        low_at = [[round(v, 2) for v in (r[0], r[3], r[4], r[1] - r[2])] for piece in near for r in piece if r[1] - r[2] < 0.15]
        book[name] = dict(metres=round(rows[-1][0], 1), top=round(rows[0][3], 2), foot=round(rows[-1][3], 2), tail=round(tail[-1][0] - last[0], 1) if tail else 0,
                          above=[round(min(gaps), 2), round(sorted(gaps)[len(gaps) // 2], 2), round(max(gaps), 2)] if gaps else None,
                          path=len(gaps), low=len(low_at), low_at=low_at[:12])
        print(name, json.dumps(book[name], ensure_ascii=False))
    pen.save(out)
    out.with_suffix('.json').write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['plan', 'cut', 'long'])
    p.add_argument('--spec', type=Path, required=True)
    p.add_argument('--survey', action='append', required=True, metavar='이름=폴더')
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--depth', type=float, default=DEPTH)
    a = p.parse_args()
    spec = json.loads(a.spec.read_text())
    sites = []
    for text in a.survey:
        name, folder = text.split('=', 1)
        site = Site(folder, spec['map'])
        sites.append((name, site, Water(site, a.depth)))
    {'plan': plan, 'cut': cuts, 'long': long}[a.what](spec, sites, a.out)


if __name__ == '__main__':
    main()
