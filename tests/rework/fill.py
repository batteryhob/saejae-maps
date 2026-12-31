"""엔진을 돌리기 전에 능선 몇 줄을 얹어 본 높이로 구덩이와 되오르는 길이 생기는지 어림한다.

quick.py가 남긴 높이에 새 능선의 원뿔 가운데 가장 높은 값만 얹는다. 길 옆 자르기와 침식은 셈하지 않으므로 마지막에는 실제 파일로 다시 잰다.
python3 -B tests/rework/fill.py SPEC.json   (map, survey, ridges, grid)
"""
import json
import math
from pathlib import Path
import sys

import numpy as np

from flood import flood
from peek import height
from pits import START, traps
from quick import CELL, load


def cone(info, H, pts):
    bx, bz = info['bounds'][:2]
    h, w = H.shape
    X, Z = np.meshgrid(bx + np.arange(w) * CELL, bz + np.arange(h) * CELL)
    out = np.full(H.shape, -1e9)
    for a, b in zip(pts, pts[1:]):
        dx, dz = b[0] - a[0], b[2] - a[2]
        t = np.clip(((X - a[0]) * dx + (Z - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
        px, pz = a[0] + dx * t, a[2] + dz * t
        far = np.hypot(X - px, Z - pz)
        left = (X - px) * dz - (Z - pz) * dx > 0  # 왼쪽은 (dz, -dx)
        lean = np.where(left, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t)
        out = np.maximum(out, a[1] + (b[1] - a[1]) * t - np.tan(np.radians(lean)) * far)
    return out


def main():
    spec = json.loads(Path(sys.argv[1]).read_text())
    info, H, _ = load(Path(spec['survey']), spec['map'])
    H = H.astype(float).copy()
    for pts in spec['ridges']:
        H = np.maximum(H, cone(info, H, pts))
    ok, mid, _, groups = traps(info, H, START[spec['map']])
    bx, bz = info['bounds'][:2]
    at = lambda c: (round(bx + (c[1] + .5) * CELL, 1), round(float(mid[c]), 1), round(bz + (c[0] + .5) * CELL, 1))
    print('되돌아오지 못하는 자리', [(len(g), at(min(g, key=lambda c: mid[c]))) for g, _ in groups])
    walk = flood(info, H, START[spec['map']], climbs=False)
    walk = walk[0] if isinstance(walk, tuple) else walk
    x0, z0, x1, z1, step = spec['grid']
    xs = np.arange(x0, x1 + .01, step)
    print('z\\x   ' + ' '.join(f'{x:5.0f}' for x in xs))
    z = z0
    while z <= z1 + .01:
        row = []
        for x in xs:
            c = (int((z - bz) / CELL), int((x - bx) / CELL))
            row.append(f'{height(info, H, x, z):4.0f}' + ('o' if c in walk else '.' if ok[c] else ' '))
        print(f'{z:5.0f} ' + ' '.join(row))
        z += step


if __name__ == '__main__':
    main()
