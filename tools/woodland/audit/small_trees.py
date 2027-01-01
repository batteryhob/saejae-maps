#!/usr/bin/env python3
"""게임에 서 있는 산 나무와 탄 나무의 크기, 찌그러짐, 뿌리와 배치 검사. numpy와 scipy 필요.

godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/small_trees.gd -- abcdefghijklmno /tmp/forest
python3 -B tools/woodland/audit/small_trees.py /tmp/forest --out /tmp/trees
  --maps bc                    바뀐 맵만 검사
  --baseline /tmp/old/trees.csv  이전 검사에 없던 경고를 실패로 처리
  --fine                       뿌리를 13점 대신 49점으로 본다. 배치를 확정할 때와 최종 검사에 쓴다

trees.csv는 전수, review.csv는 검수 후보. 작은 나무와 길/지물 주변은 관찰 대상으로만 둔다.
찌그러짐, 수관 파묻힘, 뜬 나무, 드러난 밑동, 묻혔다 다시 나온 뿌리가 있으면 실패한다. 2는 입력 오류.
"""
import argparse
import csv
import json
import math
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import ConvexHull, cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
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
# 뿌리가 땅 위로 1 cm를 넘지 않으면 묻힌 것이고, 그 뒤에 3 cm를 넘으면 줄기에서 떨어진 조각으로 보인다.
SUNK, AGAIN = .01, .03
# 밑동 하나에서 나오는 뿌리의 수. 가장 적은 것과 많은 것
COUNT = 3, 5
# 뿌리의 고리 사이를 보는 점의 수. 기본은 빠른 13점이고 --fine은 49점이다.
QUICK, FINE = 13, 49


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
    """모델과 거리마다 (모델, 거리, 그 모델로 선 나무의 번호, 줄기 그물의 점, 변, seat).
    seat에 점 번호를 넣으면 나무마다 그 점이 게임에서 서는 자리를 준다."""
    for model, tiers in woods.items():
        who = np.flatnonzero([r[0] == model for r in rows])
        if not len(who):
            continue
        foot = np.array([rows[i][1:4] for i in who])[:, None, None]
        turn = np.array([axes(rows[i]).T for i in who])[:, None, None]
        channel, thick = (0, .216) if model.startswith('birch') else (1, .30)
        for lod, (at, n, m) in enumerate(tiers):
            verts, normals = np.frombuffer(raw, '<f4', count=6*n, offset=at).reshape(2, n, 3).astype(float)
            girth = np.frombuffer(raw, '<f4', count=4*n, offset=at+24*n).reshape(n, 4)[:, channel]
            sides = np.frombuffer(raw, '<i4', count=m, offset=at+40*n).reshape(-1, 3)[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
            yield model, lod, who, verts, sides, lambda ids: follow(land, verts[ids], normals[ids], girth[ids], thick, turn, foot)


def bared(raw, rows, woods, land):
    """나무마다 땅속에 둔 열린 가장자리(줄기 밑과 뿌리 끝)가 세 거리의 모델에서 땅 위로 가장 높이 나온 만큼. 음수는 묻힌 깊이다."""
    worst = np.full(len(rows), -np.inf)
    steps = np.linspace(0, 1, 9)[:, None]
    for _, _, who, verts, sides, seat in stands(raw, rows, woods, land):
        weld = np.unique(verts.round(4), axis=0, return_inverse=True)[1].reshape(-1)
        _, first, used = np.unique(np.sort(weld[sides], axis=1), axis=0, return_index=True, return_counts=True)
        rim = sides[first[used == 1]]
        stood = seat(rim[(verts[rim, 1] < -.1).all(1)])
        line = stood[:, :, :1] + steps * (stood[:, :, 1:] - stood[:, :, :1])
        worst[who] = np.maximum(worst[who], (line[..., 1] - land.soil(line[..., [0, 2]])[0]).max((1, 2)))
    return worst


def roots(verts, sides):
    """뿌리마다 줄기 쪽부터 차례로 놓인 고리(고리 × 점)의 점 번호. 고리로 나눌 수 없는 뿌리가 있으면 비어 있다.
    far_roots.gd와 같이, 첫 점이 든 조각(줄기)이 아니면서 땅속에서 끝나고 허리 아래에 머무는 조각을 뿌리로 본다."""
    part = connected_components(coo_matrix((np.ones(len(sides)), sides.T), (len(verts),) * 2), directed=False)[1]
    out = []
    for k in np.unique(part[verts[:, 1] < -.1]):
        ids = np.flatnonzero(part == k)
        if k == part[0] or verts[ids, 1].max() >= .9:
            continue
        # 고리의 끝 점은 첫 점과 겹친다. 첫 점이 처음 되풀이되는 데까지가 한 고리다.
        same = np.flatnonzero(np.abs(verts[ids] - verts[ids[0]]).max(1) < 1e-4)
        wide = same[1] + 1 if len(same) > 1 else 0
        if wide < 4 or len(ids) < 2 * wide or len(ids) % wide:
            return []
        ring = ids.reshape(-1, wide)
        if np.abs(verts[ring[:, 0]] - verts[ring[:, -1]]).max() > 1e-4:
            return []
        out.append(ring)
    return out


def resurfaced(raw, rows, woods, land, samples=QUICK):
    """나무마다 뿌리가 땅에 묻힌 뒤 줄기에서 더 먼 곳에 다시 나온 가장 큰 높이와 그 거리 단계, 자리. 다시 나오지 않으면 0이다.
    기본 13점의 자리는 늘 함께 본다. samples를 늘려도 13점에서 걸린 나무가 빠지거나 값이 작아지지 않는다."""
    again = [(0., None, None, None, None)] * len(rows)
    steps = np.union1d(np.linspace(0, 1, QUICK), np.linspace(0, 1, samples))[:, None, None]
    for model, lod, who, verts, sides, seat in stands(raw, rows, woods, land):
        tubes = roots(verts, sides)
        if lod == 0:
            count = len(tubes)
        if len(tubes) != count or not COUNT[0] <= count <= COUNT[1]:
            raise ValueError(f'{model} 거리 {lod}에서 읽은 뿌리 {len(tubes)}개, 근경 {count}개. 같은 수로 {COUNT[0]}~{COUNT[1]}개여야 한다')
        for ring in tubes:
            # 뿌리의 겉을 고리의 점과 그 사이 가운데에서 줄기 쪽부터 끝까지 훑는다.
            skin = seat(ring)
            skin = np.concatenate([skin[:, :, :-1], (skin[:, :, :-1] + skin[:, :, 1:]) / 2], 2)
            for n in range(0, len(who), 32):  # 메모리를 아끼려고 나무를 나누어 본다
                part = skin[n:n+32]
                line = (part[:, :-1, None] + steps * (part[:, 1:, None] - part[:, :-1, None])).reshape(len(part), -1, *part.shape[2:])
                gap = line[..., 1] - land.soil(line[..., [0, 2]])[0]
                high = gap.max(-1)
                high[~np.maximum.accumulate(high <= SUNK, 1)] = 0
                for i in np.flatnonzero(high.max(1) > SUNK):
                    j = high[i].argmax()
                    again[who[n+i]] = max(again[who[n+i]], (high[i, j], lod, *line[i, j, gap[i, j].argmax()]))
    return again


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


def scan(folder, k, samples=QUICK):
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
    bare, again = bared(raw, rows, source['woods'], seat), resurfaced(raw, rows, source['woods'], seat, samples)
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
        block = list(scan(args.raw, k, args.samples))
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
    print('trees', len(rows) - fire, 'burnt', fire, 'review', len(review), 'new', sum(bool(r['new']) for r in rows), 'samples', args.samples)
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
    parser.add_argument('--fine', dest='samples', action='store_const', const=FINE, default=QUICK)
    try:
        sys.exit(run(parser.parse_args()))
    except (OSError, KeyError, ValueError, IndexError) as error:
        parser.error(str(error))
