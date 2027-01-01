#!/usr/bin/env python3
"""게임에 서 있는 산 나무와 탄 나무의 크기, 찌그러짐, 밑동과 배치 검사. numpy와 scipy 필요.

godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/small_trees.gd -- abcdefghijklmno /tmp/forest
python3 -B tools/woodland/audit/small_trees.py /tmp/forest --out /tmp/trees
  --maps bc                    바뀐 맵만 검사
  --baseline /tmp/old/trees.csv  이전 검사에 없던 경고를 실패로 처리

trees.csv는 전수, review.csv는 검수 후보. 작은 나무와 길/지물 주변은 관찰 대상으로만 둔다.
찌그러짐, 수관 파묻힘, 뜬 나무, 드러난 밑단, 묻혔다 다시 나온 밑동이 있으면 실패한다. 2는 입력 오류.
"""
import argparse
import csv
import json
import math
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from scipy.spatial import ConvexHull, cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from tools.woodland.audit.foot import COUNT, measure, read
from tools.woodland.audit.rooting import Land, follow
from tools.woodland.placement.refit.bins import bend

MAPS = 'abcdefghijklmno'
# 수집기가 나누어 적는 나무. 심은 나무, 별도 장면의 소나무, D 절벽 위 세 그루, 선 채 탄 나무. 불이 지나간 맵은 BURNT다.
KINDS, BURNT = ('rows', 'fixed', 'crest', 'burnt'), 'kl'
# 짧은 소나무와 작은 교목을 함께 본다.
SMALL_HEIGHT, SMALL_SCALE = 4.7, .65
# 같은 원본을 서로 다른 방위에서 비교한다. 기울기 때문에 드러나는 폭도 포함한다.
ANGLES = np.arange(16) * math.pi / 16
AXES = np.array([np.cos(ANGLES), np.sin(ANGLES)])
# 묻혔다가 다시 나온 데가 3 cm를 넘으면 줄기에서 떨어진 조각으로 보인다. 묻혔다고 보는 높이는 foot.py의 SUNK다.
AGAIN = .03
BATCH = 64  # 메모리를 아끼려고 한 번에 세워 보는 나무의 수


class Terrain(Land):
    """맵의 지면. 격자 밖은 추정하지 않는다."""
    def __init__(self, header, raw):
        offset, x, z, cell, nx, nz = header
        super().__init__(np.frombuffer(raw, '<f4', count=int(nx*nz), offset=int(offset)).reshape(int(nz), int(nx)), (x, z), cell)

    def at(self, points):
        grid = (points - self.origin) / self.cell
        return np.where(((grid >= 0) & (grid <= self.last)).all(-1), self.soil(points)[0], np.nan)


def closest(points, labels, starts, ends):
    """지면에 투영한 선분 또는 점까지의 거리. 길 위에서 보이는지는 별도 검수한다."""
    starts = np.asarray(starts)
    delta = np.asarray(ends) - starts
    distance = np.sum(delta**2, axis=1)
    distance[distance == 0] = 1
    best, names = np.full(len(points), np.inf), np.full(len(points), '', dtype=object)
    for name, a, d, length2 in zip(labels, starts, delta, distance):
        vec = points - a
        t = np.clip((vec @ d) / length2, 0, 1)
        dsq = np.sum((vec - t[:, None] * d)**2, axis=1)
        better = dsq < best
        best[better], names[better] = dsq[better], name
    return names, np.sqrt(best)


def profile(raw, surfaces, tag):
    verts = np.concatenate([np.frombuffer(raw, '<f4', count=3*n, offset=offset).reshape(n, 3)
                            for offset, n in surfaces])
    verts = bend(verts, tag)
    # 모든 선형 투영의 최댓값과 최솟값은 볼록 껍질의 꼭짓점에 있다.
    hull = verts[ConvexHull(verts).vertices]
    top = verts[:, 1].max()
    # 몸통 밑과 뿌리의 의도한 파묻힘을 제외하고 위쪽 60%의 꼭짓점을 검사한다.
    return hull, top, verts[verts[:, 1] >= .4 * top]


def axes(row):
    """배치 행의 x, y, z 축. D의 독립 장면은 두 수평 축의 크기가 서로 다르다."""
    a, b, c, h, d = row[4:9]
    zx, zz = row[12:] or (-b, a)
    return np.array([[a, 0, b], [c, h, d], [zx, 0, zz]])


def stands(raw, rows, woods, land):
    """모델과 거리마다 (모델, 거리, 그 모델로 선 나무의 번호, 줄기 그물의 점, 면, seat). 나무는 굽은 꼴과 BATCH로 나누어 준다.
    seat에 점 번호를 넣으면 나무마다 그 점이 게임에서 서는 자리를 준다. 줄기 셰이더와 같이 먼저 굽히고 땅에 앉힌다."""
    for model, tiers in woods.items():
        groups = {}
        for i, r in enumerate(rows):
            if r[0] == model:
                groups.setdefault(r[9], []).append(i)
        channel, thick = (0, .216) if model.startswith('birch') else (1, .30)
        for lod, (at, n, m) in enumerate(tiers):
            verts, normals = np.frombuffer(raw, '<f4', count=6*n, offset=at).reshape(2, n, 3).astype(float)
            girth = np.frombuffer(raw, '<f4', count=4*n, offset=at+24*n).reshape(n, 4)[:, channel]
            faces = np.frombuffer(raw, '<i4', count=m, offset=at+40*n).reshape(-1, 3)
            for tag, trees in groups.items():
                bent = bend(verts, tag)
                for k in range(0, len(trees), BATCH):
                    who = np.array(trees[k:k+BATCH])
                    foot = np.array([rows[i][1:4] for i in who])[:, None]
                    turn = np.array([axes(rows[i]).T for i in who])[:, None]
                    yield model, lod, who, verts, faces, lambda ids: follow(land, bent[ids], normals[ids], girth[ids], thick, turn, foot)


def grounded(raw, rows, woods, land):
    """나무마다 세 거리의 모델을 모두 세워 잰다. 땅속에 둔 밑단이 땅 위로 가장 높이 나온 만큼(음수는 묻힌 깊이)과,
    밑동이 땅에 묻힌 뒤 줄기와 떨어져 다시 나온 가장 큰 높이, 그 거리 단계, 자리. 다시 나오지 않으면 0이다."""
    if short := [model for model, tiers in woods.items() if len(tiers) != 3]:
        raise ValueError(f'세 거리의 줄기가 다 적혀 있지 않은 모델 {short}')
    bare, again = np.full(len(rows), -np.inf), [(0., None, None, None, None)] * len(rows)
    feet, lobes = {}, {}
    for model, lod, who, verts, faces, seat in stands(raw, rows, woods, land):
        if (model, lod) not in feet:
            try:
                faces, rim, count = read(verts, faces)
            except ValueError as error:
                raise ValueError(f'{model} 거리 {lod}의 밑동을 읽지 못했다. {error}') from None
            if count != lobes.setdefault(model, count) or not COUNT[0] <= count <= COUNT[1]:
                raise ValueError(f'{model} 거리 {lod}의 갈래 {count}개, 근경 {lobes[model]}개. 같은 수로 {COUNT[0]}~{COUNT[1]}개여야 한다')
            ids, faces = np.unique(faces, return_inverse=True)
            feet[model, lod] = ids, faces.reshape(-1, 3), np.searchsorted(ids, rim)
        ids, faces, rim = feet[model, lod]
        hem, loose = measure(land, seat(ids), verts[ids, 1], faces, rim)
        bare[who] = np.maximum(bare[who], hem)
        for i, (high, *at) in zip(who, loose):
            if high > again[i][0]:
                again[i] = high, lod, *at
    return bare, again


def is_small(height, sy, width):
    return height <= SMALL_HEIGHT or sy <= SMALL_SCALE or width <= .5


def flags(height, sy, width, sink, buried, bare, again):
    small = is_small(height, sy, width)
    warning = []
    if width < .45 and width / sy <= .80001:
        warning.append('squeezed')
    if buried > .05:
        warning.append('buried')
    if sink is not None and sink < -.02:
        warning.append('floating')
    if bare > .02:
        warning.append('bared')
    if again > AGAIN:
        warning.append('resurfaced')
    return small, '+'.join(warning)


def scan(folder, k):
    source = json.loads((folder / f'{k}.json').read_text())
    raw = (folder / f'{k}.bin').read_bytes()
    terrain = Terrain(source['height'], raw)
    solids = {(float(np.float32(x)), float(np.float32(z))): (f'{name}[{n}]', y)
              for name, n, x, y, z in source['solids']}
    if not source['rows'] or (k == 'd' and len(source['crest']) != 3):
        raise ValueError(f'{k} 나무 표가 비어 있거나 절벽 나무 수가 다르다')
    kinds, rows = zip(*[(kind, r) for kind in KINDS for r in source.get(kind, [])])
    points = np.array([[r[1], r[3]] for r in rows])
    soil = terrain.at(points)
    labels, starts, ends = zip(*[(name, a, b) for name, line in source['trails'].items()
                                 for a, b in zip(line, line[1:])])
    trail, path_d = closest(points, labels, starts, ends)
    sites = list(source['places'].values())
    place, site_d = closest(points, source['places'], sites, sites)
    neighbours, others = cKDTree(points).query(points, k=2)
    seat = Terrain([source['seat'], *source['height'][1:]], raw)
    bare, again = grounded(raw, rows, source['woods'], seat)
    models = {}
    seen = set()
    for i, (model, x, y, z, a, b, _, h, _, tag, sx, sz, *_) in enumerate(rows):
        if (sx, sz) in seen or h <= 0 or not math.isfinite(h) or math.hypot(a, b) <= 0:
            raise ValueError(f'{k} 나무 중복 또는 잘못된 배율 {model} {sx} {sz}')
        seen.add((sx, sz))
        burnt = kinds[i] == 'burnt'
        if (model, tag, burnt) not in models:  # 탄 나무에는 잎이 없다
            models[model, tag, burnt] = profile(raw, source['models'][model][:1 if burnt else None], tag)
        hull, top, crown = models[model, tag, burnt]
        basis = axes(rows[i])[:, [0, 2]]
        spans = np.ptp((hull @ basis) @ AXES, axis=0)
        width = np.linalg.norm(basis[[0, 2]], axis=1).min()
        crest = kinds[i] == 'crest'
        label, base = solids.pop((x, z), ('', None))
        # M 큰벽처럼 골짜기 격자 위에 별도 절벽을 세운 곳은 지물의 고도를 쓴다.
        floor = soil[i]
        ref = 'crest' if crest else 'grid'
        if label and (not math.isfinite(floor) or abs(floor - base) > 2.):
            floor, ref = base, 'solid'
        if not crest and not math.isfinite(floor):
            raise ValueError(f'{k} 지면 범위 밖 {x} {z}')
        sink = None if crest else floor - y
        height = top * h - (sink or 0)
        buried = 0.
        if ref == 'grid' and is_small(height, h, width):
            ground = terrain.at(crown @ basis + points[i])
            buried = np.mean(crown[:, 1] * h + y < ground - .1)
        small, warning = flags(height, h, width, sink, buried, bare[i], again[i][0])
        other = rows[others[i, 1]]
        focus = small and (site_d[i] <= 10 or path_d[i] <= 5)
        yield dict(map=k, model=model, x=x, z=z, seed_x=sx, seed_z=sz, y=y, solid=label, burnt=int(burnt), floor=ref,
                   height=height, min_width=spans.min(), max_width=spans.max(), scale_y=h,
                   scale_xz=width, ratio=width/h, root_sink=sink, root_bare=bare[i],
                   **dict(zip(('root_again', 'again_lod', 'again_x', 'again_y', 'again_z'), again[i])),
                   buried_part=buried if small and ref == 'grid' else None,
                   trail=trail[i], trail_m=path_d[i], place=place[i], place_m=site_d[i],
                   closest=other[0], closest_m=neighbours[i, 1], closest_x=other[1], closest_z=other[3],
                   small=int(small), focus=int(focus), warning=warning)
    if solids:
        raise ValueError(f'{k} 나무가 빠진 고정 지물 {list(solids.values())}')


def key(row):
    return row['map'], row['model'], round(float(row['seed_x']), 4), round(float(row['seed_z']), 4)


def run(args):
    maps = args.maps
    if not maps or len(set(maps)) != len(maps) or set(maps) - set(MAPS):
        raise ValueError(f'검사할 맵 지정 오류 {maps}')
    old = {}
    if args.baseline:
        with args.baseline.open() as f:
            old = {key(r): r for r in csv.DictReader(f)}
        if set(maps) - {k[0] for k in old}:
            raise ValueError('기준표에 없는 맵')
    rows = []
    for k in maps:
        block = list(scan(args.raw, k))
        burnt = sum(r['burnt'] for r in block)
        print(k, len(block) - burnt, 'burnt', burnt, 'solids', sum(bool(r['solid']) for r in block), 'small', sum(r['small'] for r in block), 'focus', sum(r['focus'] for r in block),
              'warnings', dict(Counter(r['warning'] for r in block if r['warning'])), flush=True)
        rows.extend(block)
    for row in rows:
        prior = old.get(key(row), {}).get('warning', '')
        row['new'] = '+'.join(w for w in row['warning'].split('+') if w and w not in prior.split('+'))
    review = sorted((r for r in rows if r['small'] or r['warning']),
                    key=lambda r: (not r['warning'], -r['focus'], r['place_m'], r['height']))
    args.out.mkdir(exist_ok=True, parents=True)
    for name, subset in [('trees', rows), ('review', review)]:
        with (args.out / (name + '.csv')).open('w', newline='') as f:
            writer = csv.DictWriter(f, fieldnames=rows[0].keys())
            writer.writeheader()
            writer.writerows(subset)
    burnt = Counter(r['map'] for r in rows if r['burnt'])
    fire = sum(burnt.values())
    print('trees', len(rows) - fire, 'burnt', fire, 'review', len(review), 'new', sum(bool(r['new']) for r in rows))
    lost = ''.join(k for k in maps if k in BURNT and not burnt[k])
    if lost:
        raise ValueError(f'탄 나무가 적혀 있지 않은 맵 {lost}. small_trees.gd로 다시 모은다')
    return int(any(r['new'] for r in rows))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('raw', type=Path)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--maps', default=MAPS)
    parser.add_argument('--baseline', type=Path)
    try:
        sys.exit(run(parser.parse_args()))
    except (OSError, KeyError, ValueError, IndexError) as error:
        parser.error(str(error))
