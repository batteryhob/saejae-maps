"""나무를 세우면 데이터가 적은 시선을 가리게 되는 자리를 찾는다. 검사용 정보다. 맵에는 아무것도 놓지 않는다.

시선은 tests/spring/qa-art가 남긴 <맵>-sight.json의 눈높이 광선과 같은 자리의 게임 카메라 광선이다. 수관은 src/geo/solids.gd의 소나무와 같은 비율로 잡는다.
땅의 높이는 quick.py의 격자에서 읽는다. 실제 수관과의 대조는 소나무를 더한 사본을 qa-art --part canopy로 돌려서 한다.

python3 -B tests/rework/canopy.py --out QUICK --map e --sight ART/e-sight.json --image OUT.png [--tree 6 10] [--try X Z ...]
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image

from quick import CELL, REACHED, load, relief

SHAPE = np.array([[0.5, 0.3], [0.62, 1.0], [0.8, 0.8], [1.0, 0.2]])  # solids.gd _crown의 높이와 반지름 비율


def lines(path):
    """통과한 '보임' 시선마다 눈높이 광선과, 화면에 들고 트인 경우의 카메라 광선."""
    out = []
    for row in json.loads(path.read_text())['records']:
        if row['desired'] != 'see' or not row['contract']['clear']:
            continue
        eye = np.array(row['from']) + [0, 1.6, 0]
        out.append((row['label'], 'eye', eye, np.array(row['to'])))
        if row['in_frame'] and row['observer']['clear']:
            out.append((row['label'], 'camera', np.array(row['camera_pos']), np.array(row['to'])))
    return out


def hits(a, b, X, Z, H, wide, tall):
    """밑동을 (X, Z)에 둔 나무의 수관이 a에서 b로 가는 선에 닿는지."""
    d = b - a
    flat = d[0] ** 2 + d[2] ** 2
    t = np.clip(((X - a[0]) * d[0] + (Z - a[2]) * d[2]) / flat, 0, 1)
    gap = np.hypot(X - a[0] - t * d[0], Z - a[2] - t * d[2])
    rel = (a[1] + t * d[1] - H) / tall
    reach = np.interp(rel, SHAPE[:, 0], SHAPE[:, 1], left=0, right=0) * wide / 2
    return gap <= reach


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--sight', type=Path, required=True)
    p.add_argument('--image', type=Path)
    p.add_argument('--json', type=Path)
    p.add_argument('--tree', type=float, nargs=2, default=[6, 10], metavar=('WIDE', 'TALL'))
    p.add_argument('--try', dest='spots', type=float, nargs=2, action='append', default=[], metavar=('X', 'Z'))
    p.add_argument('--scale', type=float, default=2.0)
    a = p.parse_args()
    info, heights, state = load(a.out, a.map)
    bx, bz = info['bounds'][:2]
    rows, cols = state.shape
    x, z = bx + (np.arange(cols) + 0.5) * CELL, bz + (np.arange(rows) + 0.5) * CELL
    X, Z = np.meshgrid(x, z)
    H = (heights[:-1, :-1] + heights[1:, :-1] + heights[:-1, 1:] + heights[1:, 1:]) / 4
    walk = (state & REACHED) > 0
    masks = dict(eye=np.zeros(H.shape, bool), camera=np.zeros(H.shape, bool))
    table = []
    for label, kind, eye, to in lines(a.sight):
        m = hits(eye, to, X, Z, H, *a.tree)
        masks[kind] |= m
        row = dict(label=label, kind=kind, metres=round(float(np.linalg.norm(to - eye)), 1), area_m2=round(float(m.sum()) * CELL ** 2, 2))
        if m.any():  # 가리는 자리 가운데 한가운데에 가장 가까운 칸. 대조군을 세울 때 쓴다
            n = np.argmin(np.hypot(X[m] - X[m].mean(), Z[m] - Z[m].mean()))
            row['worst'] = [round(float(X[m][n]), 2), round(float(H[m][n]), 2), round(float(Z[m][n]), 2)]
            row['box'] = [round(float(v), 1) for v in (X[m].min(), Z[m].min(), X[m].max(), Z[m].max())]
        table.append(row)
        for sx, sz in a.spots:
            i, k = int((sx - bx) / CELL), int((sz - bz) / CELL)
            if hits(eye, to, np.array(sx), np.array(sz), H[k, i], *a.tree):
                print(f'({sx:g}, {sz:g})의 나무가 {label}의 {kind} 광선을 가린다')
    both = masks['eye'] | masks['camera']
    total = dict(map=a.map, tree=dict(wide=a.tree[0], tall=a.tree[1]), lines=len(table),
                 eye_m2=round(float(masks['eye'].sum()) * CELL ** 2, 2), camera_m2=round(float(masks['camera'].sum()) * CELL ** 2, 2),
                 any_m2=round(float(both.sum()) * CELL ** 2, 2), walkable_m2=round(float((both & walk).sum()) * CELL ** 2, 2), sights=table)
    print({k: v for k, v in total.items() if k != 'sights'})
    for sx, sz in a.spots:
        i, k = int((sx - bx) / CELL), int((sz - bz) / CELL)
        print(f'({sx:g}, {sz:g}) 땅 {H[k, i]:.1f} m', '걷는 바닥' if walk[k, i] else '비탈')
    if a.json:
        a.json.write_text(json.dumps(total, ensure_ascii=False, indent=2) + '\n')
    if a.image:
        im = np.asarray(relief(info, heights, state, a.image, scale=a.scale, labels=False)).astype(float)
        cx = np.clip((np.arange(im.shape[1]) + 0.5) / a.scale / CELL, 0, cols - 1).astype(int)
        cz = np.clip((np.arange(im.shape[0]) + 0.5) / a.scale / CELL, 0, rows - 1).astype(int)
        for name, color in (('camera', (240, 170, 0)), ('eye', (200, 0, 40))):
            m = masks[name][np.ix_(cz, cx)]
            im[m] = im[m] * 0.3 + np.array(color) * 0.7
        Image.fromarray(im.clip(0, 255).astype(np.uint8)).save(a.image)
        print(a.image)


if __name__ == '__main__':
    main()
