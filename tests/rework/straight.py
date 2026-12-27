"""스틱 하나를 붙들고 얼마나 곧게 달릴 수 있는지 높이 격자에서 잰다. 전후 두 조사를 주면 나란히 적는다.

걸을 수 있는 칸만 지나며 벽에 닿으면 거기서 끝난다. 실제로는 벽을 따라 미끄러지기도 하므로 게임에서 잰 값과 다르고, 같은 자로 잰 전후만 견준다.
싸움터처럼 넓은 바닥에서는 길게 나오는 것이 당연하다. 여기서는 길이 곧아져 조작할 일이 없는 구간을 찾는다.
"""
import argparse
import math
from pathlib import Path

import numpy as np

from flood import walkable
from quick import CELL, REACHED, load

STEP, FAR = 0.75, 260.0
BODY = 0.35  # 플레이어 캡슐의 반지름


def rocks(info, extra):
    """바위와 집이 땅을 덮는 타원. 소나무는 줄기만 막으므로 뺀다."""
    out = [(row['size'][0], row['size'][2], *at) for row in info['solids'].values() if row['kind'] != 'pine' for at in row['at']]
    return [(sx, sz, x, z, yaw) for sx, sz, x, _, z, yaw in out] + extra


def blocked(info, shape, extra):
    bx, bz = info['bounds'][:2]
    x = bx + (np.arange(shape[1]) + 0.5) * CELL
    z = bz + (np.arange(shape[0]) + 0.5) * CELL
    X, Z = np.meshgrid(x, z)
    out = np.zeros(shape, bool)
    for sx, sz, cx, cz, yaw in rocks(info, extra):
        c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        u, v = (X - cx) * c - (Z - cz) * s, (X - cx) * s + (Z - cz) * c
        out |= (u / (sx / 2 + BODY)) ** 2 + (v / (sz / 2 + BODY)) ** 2 <= 1.0
    return out


def runs(out, key, turn, box, extra=()):
    info, H, state = load(out, key)
    ok = walkable(H)
    rows, cols = min(ok.shape[0], state.shape[0]), min(ok.shape[1], state.shape[1])
    ok = ok[:rows, :cols] & ((state[:rows, :cols] & REACHED) > 0) & ~blocked(info, (rows, cols), list(extra))
    bx, bz = info['bounds'][:2]
    if box:
        x, z = bx + (np.arange(cols) + 0.5) * CELL, bz + (np.arange(rows) + 0.5) * CELL
        ok &= ((z >= box[1]) & (z <= box[3]))[:, None] & ((x >= box[0]) & (x <= box[2]))[None, :]
    k, i = np.nonzero(ok)
    x0, z0 = (i + 0.5), (k + 0.5)
    found = []
    for deg in np.arange(0, 360, turn):
        dx, dz = -math.sin(math.radians(deg)) * STEP / CELL, -math.cos(math.radians(deg)) * STEP / CELL
        alive = np.arange(len(x0))
        far = np.zeros(len(x0))
        for n in range(1, int(FAR / STEP)):
            u, v = (x0[alive] + dx * n).astype(int), (z0[alive] + dz * n).astype(int)
            good = (u >= 0) & (v >= 0) & (u < cols) & (v < rows)
            good[good] = ok[v[good], u[good]]
            alive = alive[good]
            if not len(alive):
                break
            far[alive] = n * STEP
        top = np.argsort(-far)[:400]
        found += [(far[t], deg, bx + x0[t] * CELL, bz + z0[t] * CELL) for t in top]
    found.sort(reverse=True)
    return info, H, found


def clusters(found, count, near):
    """시작과 끝이 모두 가까운 것은 하나로 본다."""
    kept = []
    for far, deg, x, z in found:
        ex, ez = x - math.sin(math.radians(deg)) * far, z - math.cos(math.radians(deg)) * far
        same = any((math.hypot(x - a, z - b) < near and math.hypot(ex - c, ez - d) < near)
                   or (math.hypot(x - c, z - d) < near and math.hypot(ex - a, ez - b) < near) for _, _, a, b, c, d in kept)
        if not same:
            kept.append((far, deg, x, z, ex, ez))
            if len(kept) == count:
                break
    return kept


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, action='append', required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--count', type=int, default=8)
    p.add_argument('--near', type=float, default=30)
    p.add_argument('--turn', type=float, default=2)
    p.add_argument('--box', type=float, nargs=4, metavar=('X0', 'Z0', 'X1', 'Z1'), help='시작과 끝이 모두 이 안에 드는 것만 적는다')
    p.add_argument('--rock', type=float, nargs=5, action='append', default=[], metavar=('SX', 'SZ', 'X', 'Z', 'YAW'), help='맵에 없는 바위를 얹어 본다')
    a = p.parse_args()
    for out in a.out:
        info, H, found = runs(out, a.map, a.turn, a.box, [tuple(r) for r in a.rock])
        print(out)
        for far, deg, x, z, ex, ez in clusters(found, a.count, a.near):
            print(f'  {far:6.1f} m  ({x:6.1f},{z:7.1f}) -> ({ex:6.1f},{ez:7.1f})  yaw {(deg + 180) % 360 - 180:6.1f}')


if __name__ == '__main__':
    main()
