"""정북 평면과 남쪽에서 내려다본 사선도를 같은 자로 나란히 그린다. 높이 격자와 재생 기록만 읽는다.

사선도는 원근이 없다. 가로 1 m는 평면과 같고, 남북과 높이는 --tilt만큼 눕혀 줄어든다. 산에 가린 길은 옅게 긋는다.
길은 재생에서 몸이 지난 자리라 실제로 걸은 선이다. 물은 골바닥에서 --depth만큼 찬 예상값이다.

../river/tests/river/relief.py에서 가져왔다. 그리는 법은 그대로다.

python3 -B tests/ridge/run.py tests/ridge/relief.py --spec SPEC.json --survey SURVEY --depth 0.25 \
    --run "main=REPLAY" --run "back=REPLAY" --png OUT.png
"""
import argparse
import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
from cut import AXIS, BLUE, INK, ORANGE, PAPER, S, SOFT, Pen, legend, shade, start_y  # noqa: E402
from dry import Land, records  # noqa: E402
from sight import grid_height  # noqa: E402
from water import Site  # noqa: E402

STYLES = {'main': (ORANGE, 3.0, None, (249, 199, 172)), 'dry': (ORANGE, 2.5, (7, 4), (249, 199, 172)),
          'back': (INK, 2.0, None, (150, 150, 150)), 'side': (INK, 1.5, (5, 3), (150, 150, 150))}


def track(text, step=1.0):
    """재생에서 몸이 지난 자리를 step마다. '폴더@끝 틱'이면 거기까지만 읽는다."""
    folder, _, last = text.partition('@')
    out = []
    for f in records(folder):
        if last and f['tick'] > int(last):
            break
        p = f['pos']
        if not out or math.dist(p, out[-1]) >= step:
            out.append(p)
    return out


class View:
    """같은 땅의 두 그림. at(x, y, z)는 종이의 자리, seen()은 땅에 가리지 않는지."""

    def __init__(self, left, top, spec, tilt=None):
        self.left, self.top, self.tilt = left, top, tilt
        self.x0, self.z0, self.x1, self.z1 = spec['crop']
        self.scale = spec['scale']
        self.near, self.zero = None, 0.0

    def row(self, y, z):
        if self.tilt is None:
            return z - self.z0
        return z * math.sin(self.tilt) - y * math.cos(self.tilt) - self.zero

    def at(self, x, y, z):
        return self.left + (x - self.x0) * self.scale, self.top + self.row(y, z) * self.scale

    def inside(self, x, z):
        return self.x0 <= x <= self.x1 and self.z0 <= z <= self.z1

    def seen(self, x, y, z, slack=2.5):
        if self.tilt is None:
            return True
        i, k = int((x - self.x0) * self.scale * S), int(self.row(y, z) * self.scale * S)
        if not (0 <= k < self.near.shape[0] and 0 <= i < self.near.shape[1]):
            return True
        return z * math.cos(self.tilt) + y * math.sin(self.tilt) >= self.near[k, i] - slack


def ground(site, land, spec):
    """평면의 색과 높이. 물과 바위까지 칠한다."""
    x0, z0, x1, z1 = spec['crop']
    base = np.asarray(shade(site, spec['crop'], spec['scale'])).astype(np.float32)
    m, n = base.shape[:2]
    xs, zs = np.meshgrid((np.arange(n) + 0.5) / spec['scale'] / S + x0, (np.arange(m) + 0.5) / spec['scale'] / S + z0)
    H = grid_height(site, xs, zs)
    k = np.clip(((zs - land.z0) / land.step).astype(int), 0, land.H.shape[0] - 1)
    i = np.clip(((xs - land.x0) / land.step).astype(int), 0, land.H.shape[1] - 1)
    base = 255 - (255 - base) * spec.get('ink', 0.8)
    wet = land.wet[k, i]
    base[wet] = base[wet] * 0.12 + np.array(BLUE) * 0.88
    for row in site.info['solids'].values():
        if row['kind'] != 'boulder':
            continue
        for x, y, z, yaw in row['at']:
            c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
            u, v = (xs - x) * c - (zs - z) * s, (xs - x) * s + (zs - z) * c
            r = (u / (row['size'][0] / 2)) ** 2 + (v / (row['size'][2] / 2)) ** 2
            on = r <= 1
            H = np.where(on, np.maximum(H, y + row['size'][1] * np.sqrt(np.clip(1 - r * 0.7, 0, 1))), H)
            base[on] = np.array((58, 58, 58)) + 40 * np.clip(1 - r[on], 0, 1)[:, None]
    return np.clip(base, 0, 255), H, zs


def lean(view, paint, H, zs):
    """먼 줄부터 칠한다. 가까운 줄이 덮으므로 가린 면은 저절로 지워진다."""
    res = view.scale * S
    sin, cos = math.sin(view.tilt), math.cos(view.tilt)
    raw = zs * sin - H * cos
    view.zero = float(raw.min()) - 6.0
    rows = np.ceil((raw - view.zero) * res).astype(int)
    tall = int(rows.max()) + 4
    out = np.full((tall, H.shape[1], 3), 255, np.float32)
    near = np.full((tall, H.shape[1]), -1e9, np.float32)
    deep = zs * cos + H * sin
    for k in range(H.shape[0] - 1):
        a, b = rows[k], rows[k + 1]
        cols = np.nonzero(b > a)[0]
        if not len(cols):
            continue
        many = (b - a)[cols]
        first = np.repeat(np.cumsum(many) - many, many)
        i = np.repeat(cols, many)
        r = np.repeat(a[cols], many) + np.arange(int(many.sum())) - first
        out[r, i] = paint[k, i]
        near[r, i] = deep[k, i]
    view.near = near
    return out


def stroke(pen, view, pts, style):
    """가린 구간은 옅고 가늘게, 보이는 구간은 제 색으로 긋는다."""
    color, width, dash, faint = STYLES[style]
    parts, part, last = [], [], None
    for p in pts:
        if not view.inside(p[0], p[2]):
            if len(part) > 1:
                parts.append((last, part))
            part, last = [], None
            continue
        see = view.seen(p[0], p[1] + 0.8, p[2])
        if last is not None and see != last:
            parts.append((last, part))
            part = part[-1:]
        part.append(view.at(*p))
        last = see
    if len(part) > 1:
        parts.append((last, part))
    for see, part in sorted(parts, key=lambda v: bool(v[0])):
        if len(part) > 1:
            if see:
                pen.line(part, PAPER, width + 2)
            pen.line(part, color if see else faint, width if see else 1.5, dash)


def heads(pen, view, pts, color, every, size):
    """가는 방향의 화살촉."""
    run, last, want = 0.0, None, every / 2
    for a, b in zip(pts, pts[1:]):
        step = math.dist((a[0], a[2]), (b[0], b[2]))
        run += step
        if run < want or step < 0.2 or not (view.inside(a[0], a[2]) and view.inside(b[0], b[2])) or not view.seen(b[0], b[1] + 0.8, b[2]):
            continue
        p, q = view.at(*a), view.at(*b)
        long = math.dist(p, q)
        if long < 0.3 or (last and math.dist(q, last) < size * 3):
            continue
        t = ((q[0] - p[0]) / long, (q[1] - p[1]) / long)
        tip = (q[0] + t[0] * size, q[1] + t[1] * size)
        side = (-t[1] * size * 0.72, t[0] * size * 0.72)
        back = (q[0] - t[0] * size * 0.55, q[1] - t[1] * size * 0.55)
        wing = [tip, (back[0] + side[0], back[1] + side[1]), (back[0] - side[0], back[1] - side[1])]
        mid = (sum(v[0] for v in wing) / 3, sum(v[1] for v in wing) / 3)
        pen.poly([(mid[0] + (v[0] - mid[0]) * 1.5, mid[1] + (v[1] - mid[1]) * 1.5) for v in wing], PAPER)
        pen.poly(wing, color)
        want, last = run + every, q


def panel(pen, view, picture, site, land, spec, tracks, name, key):
    pen.im.paste(Image.fromarray(np.clip(picture, 0, 255).astype(np.uint8)), (round(view.left * S), round(view.top * S)))
    y0 = start_y(site)
    for style, name_ in spec['order']:
        if name_ in tracks:
            stroke(pen, view, tracks[name_], style)
    for style, name_ in spec['order']:
        if name_ in tracks:
            heads(pen, view, tracks[name_], STYLES[style][0], spec.get('every', 70), 5.5 if style in ('main', 'dry') else 4.5)
    for stream in site.streams:
        rows = [(s[1], land.site.height(s[1], s[3]), s[3]) for s in site.down(stream)]
        heads(pen, view, rows, (12, 62, 128), spec.get('flow', 45), 4.5)
    for a, b in spec.get('falls', []):
        p, q = [view.at(x, site.height(x, z), z) for x, z in (a, b)]
        pen.line([p, q], BLUE, 2.5, (4, 3))
    for row in spec['labels']:
        x, z = row['at']
        shift = row.get(key)
        if not shift or not view.inside(x, z):
            continue
        y = site.height(x, z)
        p = view.at(x, y, z)
        q = (p[0] + shift[0], p[1] + shift[1])
        pen.line([p, q], INK, 1)
        pen.dot(*p, 3.5, INK)
        rise = y - y0
        text = row['text'] + (f' {rise:+.0f} m' if row.get('high', True) and abs(rise) >= 0.5 else '')
        pen.text(q[0] + (3 if shift[0] >= 0 else -3), q[1], text, 12, INK, False, 'lm' if shift[0] >= 0 else 'rm', PAPER)
    pen.text(view.left, view.top - 24, name, 15, INK, True)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--spec', type=Path, required=True)
    p.add_argument('--survey', type=Path, required=True)
    p.add_argument('--depth', type=float, default=0.25)
    p.add_argument('--run', action='append', default=[], metavar='이름=폴더')
    p.add_argument('--png', type=Path, required=True)
    a = p.parse_args()
    spec = json.loads(a.spec.read_text())
    site = Site(a.survey, spec['map'])
    land = Land(site, a.depth)
    tracks = {}
    for text in a.run:
        name, folder = text.split('=', 1)
        tracks[name] = track(folder)
    for name, floors in spec.get('floors', {}).items():
        tracks[name] = [(s[1], site.height(s[1], s[3]), s[3]) for f in floors for s in site.stations(f)]
    x0, z0, x1, z1 = spec['crop']
    paint, H, zs = ground(site, land, spec)
    top, gap = 118, 34
    flat = View(28, top, spec)
    tilted = View(28 + (x1 - x0) * spec['scale'] + gap, top, spec, math.radians(spec['tilt']))
    side = lean(tilted, paint, H, zs)
    tall = max(paint.shape[0], side.shape[0]) / S
    pen = Pen(28 * 2 + 2 * (x1 - x0) * spec['scale'] + gap, top + tall + 40)
    pen.text(28, 14, spec['title'], 18, INK, True)
    items = [('fill', BLUE, f'젖는 땅(골바닥에서 {a.depth:g} m)')]
    for style, name in spec['order']:
        if name in tracks and name in spec['names']:
            items.append(('dash' if STYLES[style][2] else 'thick' if style == 'main' else 'line', STYLES[style][0], spec['names'][name]))
    legend(pen, 28, 46, items)
    panel(pen, flat, paint, site, land, spec, tracks, '정북. 위가 북쪽이다', 'plan')
    panel(pen, tilted, side, site, land, spec, tracks, f"사선. 남쪽 위에서 {spec['tilt']:g}도로 내려다본다", 'oblique')
    foot = top + paint.shape[0] / S
    pen.line([(28, top), (28 + (x1 - x0) * spec['scale'], top), (28 + (x1 - x0) * spec['scale'], foot), (28, foot), (28, top)], AXIS, 1)
    for left in (28, tilted.left):
        base = top + tall + 18
        pen.line([(left, base), (left + 100 * spec['scale'], base)], INK, 2)
        pen.text(left + 100 * spec['scale'] + 8, base, '100 m', 12, INK, False, 'lm')
    pen.text(28 + (x1 - x0) * spec['scale'] - 8, top + 8, '북 ↑', 12, SOFT, True, 'ra', PAPER)
    pen.save(a.png)


if __name__ == '__main__':
    main()
