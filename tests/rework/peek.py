"""quick.py가 남긴 높이 격자를 숫자로 읽는다. 격자 표나 꺾은선을 따라간 단면을 찍는다."""
import argparse
import math
from pathlib import Path

import numpy as np

from quick import CELL, MAIN, REACHED, load


def height(info, H, x, z):
    bx, bz, _, _ = info['bounds']
    gx = min(max((x - bx) / CELL, 0), H.shape[1] - 1.001)
    gz = min(max((z - bz) / CELL, 0), H.shape[0] - 1.001)
    i, k = int(gx), int(gz)
    fx, fz = gx - i, gz - k
    return (H[k, i] * (1 - fx) * (1 - fz) + H[k, i + 1] * fx * (1 - fz)
            + H[k + 1, i] * (1 - fx) * fz + H[k + 1, i + 1] * fx * fz)


def mark(info, state, x, z):
    bx, bz, _, _ = info['bounds']
    i = min(max(int((x - bx) / CELL), 0), state.shape[1] - 1)
    k = min(max(int((z - bz) / CELL), 0), state.shape[0] - 1)
    s = state[k, i]
    return 'm' if s & REACHED and s & MAIN else 'o' if s & REACHED else ' '


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--grid', type=float, nargs=5, metavar=('X0', 'Z0', 'X1', 'Z1', 'STEP'))
    p.add_argument('--line', type=float, nargs='+', help='x z x z ...')
    p.add_argument('--step', type=float, default=5)
    a = p.parse_args()
    info, H, state = load(a.out, a.map)
    if a.grid:
        x0, z0, x1, z1, step = a.grid
        xs = np.arange(x0, x1 + 0.01, step)
        print('z\\x   ' + ' '.join(f'{x:5.0f}' for x in xs))
        z = z0
        while z <= z1 + 0.01:
            print(f'{z:5.0f} ' + ' '.join(f'{height(info, H, x, z):4.0f}{mark(info, state, x, z)}' for x in xs))
            z += step
    if a.line:
        pts = list(zip(a.line[::2], a.line[1::2]))
        far = 0.0
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            long = math.hypot(bx - ax, bz - az)
            n = max(1, round(long / a.step))
            for k in range(n + (1 if (bx, bz) == pts[-1] else 0)):
                t = k / n
                x, z = ax + (bx - ax) * t, az + (bz - az) * t
                print(f'{far + long * t:7.1f} m  ({x:7.1f},{z:7.1f})  {height(info, H, x, z):6.1f} {mark(info, state, x, z)}')
            far += long


if __name__ == '__main__':
    main()
