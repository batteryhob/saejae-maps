"""위에서 곧게 내려 쏜 레이로 발이 닿는 면의 높이를 재고, 이웃한 자리의 높이가 갑자기 달라지는 곳을 찾는다(falls.py, rays.gd).

지형 격자에는 벽 덮개와 바위가 없다. 벽 꼭대기의 덮개와 지면이 만나는 자리처럼 두 면이 겹친 곳은 여기서 본다.

python3 -B tests/river/run.py tests/river/top.py --map d --box X0 Z0 X1 Z1 [--step 0.25] [--from 130] [--jump 0.5] --source A [--source B] [--json OUT] [--table]
"""
import argparse
import json
from pathlib import Path

import numpy as np

from falls import shoot


def scan(source, key, xs, zs, high, low):
    rays = [[float(x), high, float(z), float(x), low, float(z)] for z in zs for x in xs]
    hits = shoot(source, key, rays)
    y = np.array([h[1] if h else np.nan for h in hits]).reshape(len(zs), len(xs))
    kind = np.array([h[4].split('/')[-1] if h else '' for h in hits]).reshape(len(zs), len(xs))
    return y, kind


def steps(xs, zs, y, kind, jump):
    """이웃한 두 자리의 높이가 jump보다 크게 다른 곳. (x, z, 낮은 쪽, 높은 쪽, 낮은 면, 높은 면)"""
    out = []
    for dz, dx in ((0, 1), (1, 0)):
        a, b = y[:y.shape[0] - dz, :y.shape[1] - dx], y[dz:, dx:]
        for k, i in np.argwhere(np.abs(a - b) > jump).tolist():
            p, q = (k, i), (k + dz, i + dx)
            low, high = (p, q) if y[p] < y[q] else (q, p)
            out.append([round(float(xs[i] + dx * 0.5 * (xs[1] - xs[0])), 2), round(float(zs[k] + dz * 0.5 * (zs[1] - zs[0])), 2),
                        round(float(y[low]), 2), round(float(y[high]), 2), kind[low], kind[high]])
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--map', required=True)
    p.add_argument('--box', type=float, nargs=4, required=True, metavar=('X0', 'Z0', 'X1', 'Z1'))
    p.add_argument('--step', type=float, default=0.25)
    p.add_argument('--from', dest='high', type=float, default=130.0)
    p.add_argument('--to', dest='low', type=float, default=-40.0)
    p.add_argument('--jump', type=float, default=0.5)
    p.add_argument('--over', type=float, default=-99.0, help='이 높이보다 낮은 두 자리 사이의 차이는 적지 않는다')
    p.add_argument('--source', type=Path, action='append', required=True)
    p.add_argument('--table', action='store_true')
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    x0, z0, x1, z1 = a.box
    xs, zs = np.arange(x0, x1 + 1e-6, a.step), np.arange(z0, z1 + 1e-6, a.step)
    out = []
    for source in a.source:
        y, kind = scan(source.resolve(), a.map, xs, zs, a.high, a.low)
        rows = [r for r in steps(xs, zs, y, kind, a.jump) if r[3] > a.over]
        out.append(dict(source=str(source), points=int(y.size), steps=rows))
        print(f'{source}: {y.size}점, {a.jump} m 넘게 꺾이는 자리 {len(rows)}')
        for r in rows[:40]:
            print('  ', r)
        if a.table:
            print('z\\x    ' + ' '.join(f'{x:6.2f}' for x in xs))
            for k, z in enumerate(zs):
                print(f'{z:7.2f} ' + ' '.join(f'{v:6.2f}' for v in y[k]))
    if a.json:
        a.json.write_text(json.dumps(out, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
