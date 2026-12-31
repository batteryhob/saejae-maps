"""큰 나무, 큰 바위, 젖은 둔덕, 물에 닳은 바위, 파편을 둘 수 있는 자리와 비워 둘 자리를 지형과 시선에서 가른다. 맵에는 아무것도 놓지 않는다.

quick.py의 격자와 qa-art가 남긴 시선, 패드로 걸은 기록만 읽는다. 여기 놓는 것은 모두 충돌이 없는 장식이라고 본다.
몸이나 카메라를 막아야 할 덩어리는 맵 자료(solids)에 두고 다시 시험한다.

비움     길 바닥, 전투터, 돌을 차는 줄, 물건 곁, 벽 앞뒤
시선     관찰 지점에서 보여야 할 표적까지의 선(눈높이, 게임 카메라)
앞길     모든 길을 양쪽으로 걸으며 게임 카메라에서 6~30 m 앞의 길바닥까지 긋는 선. 지형에 이미 막힌 선은 뺀다
카메라   길 위의 몸 둘레를 도는 카메라가 덩어리 속에 드는 자리. 시선을 위로 10도, 평소 -8도, 아래로 -30도 둔다
벼랑 끝  걷는 바닥에서 2.5 m 안에 3 m 넘게 떨어지는 가장자리. 풀과 눈이 덮으면 안 되는 띠다

python3 -B tests/river/zones.py --out SURVEY --map d --sight ART/d-sight.json --run REPLAY/d-main … --png OUT.png --json OUT.json
"""
import argparse
import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation, distance_transform_edt, label, minimum_filter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
from canopy import SHAPE, lines  # noqa: E402
from cut import AXIS, BLUE, INK, ORANGE, PAPER, S, SOFT, Pen, shade, start_y  # noqa: E402
from dry import EIGHT, Land, frames, steep  # noqa: E402
from sight import grid_height  # noqa: E402
from water import Site  # noqa: E402

AQUA = (0, 184, 148)
PIVOT, ARM = 1.507, 5.5     # 카메라가 도는 중심의 높이와 팔 길이
EYES = [(ARM * math.cos(math.radians(p)), PIVOT - ARM * math.sin(math.radians(p))) for p in (10, -8, -30)]  # (뒤로, 위로)
AHEAD = (6.0, 12.0, 18.0, 24.0, 30.0)
ROCK = np.array([[-0.35, 0.78], [0.0, 0.95], [0.12, 1.0], [0.5, 0.92], [0.82, 0.62], [1.0, 0.26]])  # solids.gd _boulder의 높이와 반지름 비율
STEEP = [math.tan(math.radians(v)) for v in (20, 35, 40, 50)]


def box(land, xs, zs, r):
    """점들을 품고 r만큼 넓힌 칸들."""
    (k0, i0), (k1, i1) = land.cell(min(xs) - r, min(zs) - r), land.cell(max(xs) + r, max(zs) + r)
    return slice(k0, k1 + 1), slice(i0, i1 + 1)


def near_line(land, part, a, b):
    """칸마다 선분까지의 거리와 선분 위의 자리, 왼쪽이면 양수."""
    vx, vz = b[0] - a[0], b[1] - a[1]
    px, pz = land.X[part] - a[0], land.Z[part] - a[1]
    t = np.clip((px * vx + pz * vz) / max(vx * vx + vz * vz, 1e-9), 0, 1)
    dx, dz = px - vx * t, pz - vz * t
    return np.hypot(dx, dz), t, dx * vz - dz * vx


def floors(land, grow, streams=False):
    """데이터에 적은 바닥의 폭 안(grow만큼 넓힌 자리)."""
    out = np.zeros(land.H.shape, bool)
    for f in land.site.floors.values():
        if (f['kind'] == 'stream') != streams:
            continue
        if f['kind'] == 'pad':
            poly = f['poly']
            part = box(land, [p[0] for p in poly], [p[1] for p in poly], grow + 1)
            X, Z = land.X[part], land.Z[part]
            odd, best = np.zeros(X.shape, bool), np.full(X.shape, np.inf)
            for a, b in zip(poly, poly[1:] + poly[:1]):
                best = np.minimum(best, near_line(land, part, a, b)[0])
                if a[1] != b[1]:
                    odd ^= ((a[1] > Z) != (b[1] > Z)) & (X < a[0] + (Z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]))
            out[part] |= odd | (best <= grow)
            continue
        for a, b in zip(f['rows'], f['rows'][1:]):
            part = box(land, [a[0], b[0]], [a[2], b[2]], max(a[4], a[5], b[4], b[5]) + grow + 1)
            far, t, side = near_line(land, part, (a[0], a[2]), (b[0], b[2]))
            wide = np.where(side > 0, a[4] + (b[4] - a[4]) * t, a[5] + (b[5] - a[5]) * t)
            out[part] |= far <= wide + grow
    return out


def walls(land, front, back):
    """벽의 앞 front m와 뒤 back m. 선의 오른쪽이 앞이다."""
    out = np.zeros(land.H.shape, bool)
    for w in land.site.info['walls'].values():
        for a, b in zip(w['line'], w['line'][1:]):
            part = box(land, [a[0], b[0]], [a[1], b[1]], max(front, back) + 1)
            far, _, side = near_line(land, part, a, b)
            out[part] |= far <= np.where(side < 0, front, back)
    return out


def keep(site, land, art, spare):
    """비워 둘 자리. spare는 장식의 반지름이다. art는 밑동이 길에서 떨어질 거리다."""
    out = dict(길=floors(land, art))
    ring = np.zeros(land.H.shape, bool)
    for row in site.info['arenas'].values():
        ring |= np.hypot(land.X - row['pos'][0], land.Z - row['pos'][2]) <= row['clear'] + spare
    out['전투터'] = ring
    things = {k: p for k, p in site.info['props'].items() if 'pos' in p}
    kicks, by = np.zeros(land.H.shape, bool), np.zeros(land.H.shape, bool)
    rocks = [p for p in things.values() if p['kind'] == 'kickrock']
    for p in things.values():
        x, _, z = p['pos']
        if p['kind'] == 'dummy' and rocks:
            r = min(rocks, key=lambda r: math.hypot(r['pos'][0] - x, r['pos'][2] - z))['pos']
            part = box(land, [x, r[0]], [z, r[2]], 3 + spare)
            kicks[part] |= near_line(land, part, (r[0], r[2]), (x, z))[0] <= 2 + spare
        elif p['kind'] not in ('hint', 'kickrock'):
            by |= np.hypot(land.X - x, land.Z - z) <= (5 if p['kind'] == 'portal' else 3) + spare
    out['차는 줄'], out['물건 곁'] = kicks, by
    out['벽 앞뒤'] = walls(land, 11 + spare, 3 + spare)
    return out


def struck(land, a, b, form, wide, tall, out):
    """a에서 b로 가는 선에 닿는 덩어리의 밑동 자리를 out에 더한다. canopy.py의 hits와 같은 셈이다."""
    part = box(land, [a[0], b[0]], [a[2], b[2]], wide / 2)
    d = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
    gap, t, _ = near_line(land, part, (a[0], a[2]), (b[0], b[2]))
    rel = (a[1] + t * d[1] - land.H[part]) / tall
    out[part] |= gap <= np.interp(rel, form[:, 0], form[:, 1], left=0, right=0) * wide / 2


def track(points, step=2.0):
    """발 자리의 목록을 step마다 하나로 줄인다."""
    out = [points[0]]
    for p in points[1:]:
        if math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) >= step:
            out.append(p)
    return out


def runs(site, folders):
    """걷는 선들. 데이터의 길 바닥과, 패드 기록에서 땅에 붙어 이어 걸은 구간."""
    out = [[(s[1], s[3]) for s in site.stations(k, 2.0)] for k, f in site.floors.items() if f['kind'] not in ('stream', 'pad')]
    for folder in folders:
        run = []
        for _, x, _, z, state in frames(folder):
            if state == 'ground' and (not run or math.hypot(x - run[-1][0], z - run[-1][1]) < 1.0):
                run.append((x, z))
            elif len(run) > 60:
                out.append(track(run))
                run = []
            else:
                run = []
        out += [track(run)] if len(run) > 60 else []
    return [r for r in out if len(r) > 3]


def looks(site, walked):
    """게임 카메라에서 앞길까지의 선 가운데 지형에 막히지 않은 것."""
    out = []
    for run in walked:
        for pts in (run, run[::-1]):
            along = np.concatenate([[0], np.cumsum([math.hypot(q[0] - p[0], q[1] - p[1]) for p, q in zip(pts, pts[1:])])])
            for n, (x, z) in enumerate(pts[:-1]):
                m = min(n + 2, len(pts) - 1)
                long = math.hypot(pts[m][0] - x, pts[m][1] - z)
                if long < 0.5:
                    continue
                way = ((pts[m][0] - x) / long, (pts[m][1] - z) / long)
                back, up = EYES[1]
                eye = (x - way[0] * back, site.height(x, z) + up, z - way[1] * back)
                for far in AHEAD:
                    k = int(np.searchsorted(along, along[n] + far))
                    if k < len(pts):
                        gx, gz = pts[k]
                        if (gx - x) * way[0] + (gz - z) * way[1] > 0.5 * math.hypot(gx - x, gz - z):  # 화면 앞쪽 60도 안
                            out.append((*eye, gx, site.height(gx, gz) + 0.5, gz))
    rows = np.array(out)
    t = np.linspace(0.02, 0.97, 48)
    over = grid_height(site, rows[:, :1] + (rows[:, 3:4] - rows[:, :1]) * t, rows[:, 2:3] + (rows[:, 5:6] - rows[:, 2:3]) * t)
    return rows[(over <= rows[:, 1:2] + (rows[:, 4:5] - rows[:, 1:2]) * t).all(1)], len(rows)


def lens(land, walked, form, wide, tall):
    """카메라가 덩어리 속에 드는 밑동 자리."""
    out = np.zeros(land.H.shape, bool)
    seen = set()
    for run in walked:
        for x, z in run:
            if land.cell(x, z) in seen:
                continue
            seen.add(land.cell(x, z))
            y = land.H[land.cell(x, z)]
            part = box(land, [x], [z], EYES[1][0] + wide / 2)
            far = np.hypot(land.X[part] - x, land.Z[part] - z)
            for back, up in EYES:
                rel = (y + up - land.H[part]) / tall
                out[part] |= np.abs(far - back) <= np.interp(rel, form[:, 0], form[:, 1], left=0, right=0) * wide / 2
    return out


def patches(land, mask, away, least=12.0):
    """이어진 자리마다 넓이, 한가운데, 고도, 길까지의 거리. 넓은 것부터."""
    names, n = label(mask, EIGHT)
    size = np.bincount(names.ravel(), minlength=n + 1) * land.step ** 2
    out = []
    for k in np.argsort(-size[1:]) + 1:
        if size[k] < least:
            break
        at = np.nonzero(names == k)
        room = distance_transform_edt(np.pad(names[at[0].min():at[0].max() + 1, at[1].min():at[1].max() + 1] == k, 1))[1:-1, 1:-1]
        c = np.unravel_index(np.argmax(room), room.shape)
        c = (int(c[0] + at[0].min()), int(c[1] + at[1].min()))
        x, z = land.spot(c)
        out.append(dict(at=[round(x, 1), round(float(land.H[c]), 1), round(z, 1)], m2=round(float(size[k]), 1),
                        near=round(float(away[at].min()), 1), half=round(float(room.max()) * land.step, 1)))
    return out


def zones(site, land, sight, folders, tree, rock):
    """이름마다 자리(bool)와 넓이."""
    slope, step = steep(site, land.X, land.Z), land.step
    way = floors(land, 0.0)
    walked = runs(site, folders)
    seen, asked = looks(site, walked)
    marks = lines(sight) if sight else []
    away = distance_transform_edt(~way) * step
    shore = distance_transform_edt(~land.wet) * step
    level = land.up[tuple(distance_transform_edt(~land.wet, return_distances=False, return_indices=True))] if land.wet.any() else np.full(land.H.shape, -np.inf)
    r = round(2.5 / step)
    foot = np.hypot(*np.mgrid[-r:r + 1, -r:r + 1]) <= r
    brink = land.dry & (land.H - minimum_filter(land.H, footprint=foot) >= 3.0)
    out, book = {}, dict(depth=land.depth, tree=list(tree), rock=list(rock), looks=dict(asked=asked, clear=len(seen)), sights=len(marks), kept={}, zones={})
    for name, form, (wide, tall), grade in (('큰 나무', SHAPE, tree, STEEP[1]), ('큰 바위', ROCK, rock, STEEP[3])):
        no = keep(site, land, 0.6 if name == '큰 나무' else 0.6 + wide / 2, wide / 2)
        for key, rows in (('시선', [(a, b) for _, _, a, b in marks]), ('앞길', [(q[:3], q[3:]) for q in seen])):
            no[key] = np.zeros(land.H.shape, bool)
            for a, b in rows:
                struck(land, a, b, form, wide, tall, no[key])
        no['카메라'] = lens(land, walked, form, wide, tall)
        no['물'] = shore <= (1.0 if name == '큰 나무' else wide / 2)
        no['벼랑 끝'] = distance_transform_edt(~brink) * step <= (0.6 if name == '큰 나무' else wide / 2)
        shut = np.logical_or.reduce(list(no.values()))
        out[name] = ~shut & (slope <= grade)
        book['kept'][name] = {k: round(float(v.sum()) * step ** 2) for k, v in no.items()}
        out[name + ' 비움'] = shut & ~no['길']
        # 규칙을 어긴 비교판(grove.py --bad)이 쓴다. 땅과 비탈은 맞지만 시선이나 카메라 때문에 비운 자리다
        out[name + ' 가림'] = (no['시선'] | no['앞길'] | no['카메라']) & ~no['길'] & ~no['물'] & (slope <= grade)
    no = keep(site, land, 0.0, 0.0)
    shut = np.logical_or.reduce([no[k] for k in ('길', '전투터', '차는 줄', '물건 곁')]) | land.wet
    out['젖은 둔덕'] = ~shut & (shore <= 3.0) & (land.H - level <= 0.7) & (slope <= STEEP[2])
    out['닳은 바위'] = ~shut & (shore <= 4.0) & (slope > STEEP[2])
    r = round(4.0 / step)
    foot = np.hypot(*np.mgrid[-r:r + 1:2, -r:r + 1:2]) <= r
    high = -minimum_filter(np.where(slope >= STEEP[3], -land.H, np.inf), footprint=foot)
    out['파편'] = ~shut & (slope >= STEEP[0]) & (slope <= STEEP[2]) & (high - land.H >= 1.0) & (shore >= 1.5)
    out['벼랑 끝'] = brink
    out['길'], out['물'] = way, land.wet
    for name, mask in out.items():
        close = mask & (away <= 15.0)
        book['zones'][name] = dict(m2=round(float(mask.sum()) * step ** 2), near_m2=round(float(close.sum()) * step ** 2))
        if name in ('큰 나무', '큰 바위', '젖은 둔덕', '파편'):
            book['zones'][name]['spots'] = patches(land, close, away)[:40]
    return out, away, book


def beside(site, land):
    """큰 바위마다 곁에 남는 마른 폭. 가장 가까운 길에 직각으로 바위의 양쪽을 잰다."""
    out = []
    for key, row in site.info['solids'].items():
        if row['kind'] not in ('boulder', 'pine'):
            continue
        for x, y, z, yaw in row['at']:
            best = None
            for k, f in site.floors.items():
                if f['kind'] in ('stream', 'pad'):
                    continue
                for s in site.stations(k):
                    d = math.hypot(s[1] - x, s[3] - z)
                    if best is None or d < best[0]:
                        best = (d, k, s)
            d, k, s = best
            gaps = []
            for sign in (1, -1):
                side, run = 0.0, 0.0
                while side < 12 and not land.dry[land.cell(x + sign * s[4] * side, z + sign * s[5] * side)]:
                    side += land.step
                while side < 24 and land.dry[land.cell(x + sign * s[4] * side, z + sign * s[5] * side)]:
                    side, run = side + land.step, run + land.step
                gaps.append(round(run, 1))
            out.append(dict(id=key, at=[x, z], size=row['size'], near=k, far=round(d, 1), left=gaps[0], right=gaps[1]))
    return out


PANELS = [('큰 나무', '큰 나무를 둘 수 있는 자리', '밑동의 비탈 35도까지'), ('큰 나무 비움', '큰 나무를 두지 않는 자리', '길 바깥에서 시선, 카메라, 벽, 싸움터 때문에 비운다'),
          ('큰 바위', '큰 바위(장식)를 둘 수 있는 자리', '비탈 50도까지'), ('큰 바위 비움', '큰 바위(장식)를 두지 않는 자리', '바위는 땅에서부터 가리므로 더 넓게 비운다'),
          ('젖은 둔덕', '젖은 둔덕', '물에서 3 m 안, 수면 위 0.7 m까지'), ('닳은 바위', '물에 닳은 바위', '물에서 4 m 안, 40도 넘는 비탈'),
          ('파편', '비탈의 파편', '50도 넘는 비탈 바로 밑 20~40도'), ('벼랑 끝', '풀과 눈이 덮으면 안 되는 끝', '2.5 m 안에서 3 m 넘게 떨어진다. 보이게 1 m 넓혀 그렸다')]


def head(pen, land, x, title):
    pen.text(x, 14, title, 18, INK, True)
    for color, text in ((ORANGE, '길 바닥'), (BLUE, f'젖는 땅(골바닥에서 {land.depth:g} m)'), (AQUA, '칸마다 이름 붙인 자리')):
        pen.poly([(x, 47), (x + 18, 47), (x + 18, 57), (x, 57)], color)
        pen.text(x + 25, 43, text, 13, SOFT)
        x += 25 + pen.wide(text, 13) + 22


def panel(pen, site, land, masks, key, left, top, crop, scale, near):
    """한 칸. 길은 주황, 젖는 땅은 파랑, key의 자리는 청록이다."""
    x0, z0, x1, z1 = crop
    wide, tall = (x1 - x0) * scale, (z1 - z0) * scale
    im = np.asarray(shade(site, crop, scale)).astype(float)
    xs, zs = (np.arange(im.shape[1]) + 0.5) / scale / S + x0, (np.arange(im.shape[0]) + 0.5) / scale / S + z0
    k = np.clip(((zs - land.z0) / land.step).astype(int), 0, land.H.shape[0] - 1)
    i = np.clip(((xs - land.x0) / land.step).astype(int), 0, land.H.shape[1] - 1)
    at = np.ix_(k, i)
    mine = masks[key] & (near <= 15.0)
    if key == '벼랑 끝':
        mine = binary_dilation(mine, EIGHT, round(1.0 / land.step))
    for mask, color, mix in ((masks['길'], ORANGE, 0.55), (masks['물'], BLUE, 0.9), (mine, AQUA, 0.6 if '비움' in key else 0.85)):
        m = mask[at]
        im[m] = im[m] * (1 - mix) + np.array(color) * mix
    pen.im.paste(Image.fromarray(np.clip(im, 0, 255).astype(np.uint8)), (round(left * S), round(top * S)))
    pen.line([(left, top), (left + wide, top), (left + wide, top + tall), (left, top + tall), (left, top)], AXIS, 1)
    bar = 100 if (x1 - x0) > 250 else 20
    pen.line([(left + 12, top + tall - 12), (left + 12 + bar * scale, top + tall - 12)], INK, 2)
    pen.text(left + 12 + bar * scale / 2, top + tall - 16, f'{bar} m', 12, INK, False, 'md', PAPER)
    pen.text(left + wide - 10, top + 10, '북 ↑', 12, SOFT, True, 'ra', PAPER)


def draw(site, land, masks, out, crop, scale, title, columns, near):
    wide, tall, gap = (crop[2] - crop[0]) * scale, (crop[3] - crop[1]) * scale, 26
    pen = Pen(gap + columns * (wide + gap), 74 + math.ceil(len(PANELS) / columns) * (tall + 62) + 6)
    head(pen, land, gap, title)
    for n, (key, name, how) in enumerate(PANELS):
        left, top = gap + (n % columns) * (wide + gap), 112 + (n // columns) * (tall + 62)
        pen.text(left, top - 40, name, 15, INK, True)
        pen.text(left, top - 20, how, 12, SOFT)
        panel(pen, site, land, masks, key, left, top, crop, scale, near)
    pen.save(out)


def closeup(site, land, masks, out, crops, keys, title, near):
    """자리마다 한 줄, 갈래마다 한 칸. crops는 [이름, x0, z0, x1, z1, 축척]이다."""
    gap = 26
    cells = [[(c[3] - c[1]) * c[5], (c[4] - c[2]) * c[5]] for c in crops]
    pen = Pen(gap + len(keys) * (max(c[0] for c in cells) + gap), 74 + sum(c[1] + 62 for c in cells) + 6)
    head(pen, land, gap, title)
    names, top = {k: (n, h) for k, n, h in PANELS}, 112
    for (name, *crop, scale), (wide, tall) in zip(crops, cells):
        for n, key in enumerate(keys):
            left = gap + n * (wide + gap)
            pen.text(left, top - 40, f'{name}. {names[key][0]}', 15, INK, True)
            pen.text(left, top - 20, names[key][1], 12, SOFT)
            panel(pen, site, land, masks, key, left, top, crop, scale, near)
        top += tall + 62
    pen.save(out)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--depth', type=float, default=0.25)
    p.add_argument('--sight', type=Path, help='tests/spring/qa-art가 남긴 <맵>-sight.json')
    p.add_argument('--run', type=Path, nargs='+', default=[], help='앞길을 잴 replay.py의 결과 폴더')
    p.add_argument('--tree', type=float, nargs=2, default=[6, 10], metavar=('WIDE', 'TALL'))
    p.add_argument('--rock', type=float, nargs=2, default=[5, 3], metavar=('WIDE', 'TALL'))
    p.add_argument('--png', type=Path)
    p.add_argument('--near', type=Path, help='확대한 그림. --part로 준 자리를 그린다')
    p.add_argument('--part', nargs=6, action='append', default=[], metavar=('이름', 'X0', 'Z0', 'X1', 'Z1', '축척'))
    p.add_argument('--keys', nargs='+', default=['큰 나무', '큰 바위', '젖은 둔덕', '닳은 바위', '파편'])
    p.add_argument('--crop', type=float, nargs=4)
    p.add_argument('--scale', type=float, default=1.1)
    p.add_argument('--columns', type=int, default=3)
    p.add_argument('--title', default='장식을 둘 수 있는 자리')
    p.add_argument('--json', type=Path)
    p.add_argument('--save', type=Path, help='자리들을 npz로 남긴다. grove.py가 읽는다')
    a = p.parse_args()
    site = Site(a.out, a.map)
    land = Land(site, a.depth)
    masks, away, book = zones(site, land, a.sight, a.run, a.tree, a.rock)
    book['rocks'] = beside(site, land)
    print(f"앞길의 선 {book['looks']['asked']}개 가운데 지형에 막히지 않은 {book['looks']['clear']}개, 관찰 지점의 선 {book['sights']}개")
    for name, rows in book['kept'].items():
        print(name, '가로막는 까닭마다의 넓이(m², 겹침):', rows)
    for name, row in book['zones'].items():
        print(f"{name}: {row['m2']} m², 길에서 15 m 안 {row['near_m2']} m²" + (f", 이어진 자리 {len(row['spots'])}곳" if 'spots' in row else ''))
    for r in book['rocks']:
        print(f"{r['id']} ({r['at'][0]}, {r['at'][1]}) {r['near']}에서 {r['far']} m, 곁의 마른 폭 왼쪽 {r['left']} 오른쪽 {r['right']}")
    if a.json:
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')
    if a.save:
        np.savez_compressed(a.save, away=away.astype(np.float32), H=land.H.astype(np.float32), **{k.replace(' ', '_'): v for k, v in masks.items()})
    if a.png:
        x0, z0, wide, tall = site.info['bounds']
        draw(site, land, masks, a.png, a.crop or [x0, z0, x0 + wide, z0 + tall], a.scale, a.title, a.columns, away)
    if a.near:
        closeup(site, land, masks, a.near, [[r[0], *map(float, r[1:])] for r in a.part], a.keys, a.title, away)


if __name__ == '__main__':
    main()
