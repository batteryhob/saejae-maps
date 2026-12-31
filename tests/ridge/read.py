"""quick.py가 남긴 높이 격자를 소수점까지 찍는다. peek.py는 1 m 단위라 물길의 턱이 보이지 않는다.

--grid X0 Z0 X1 Z1 DX DZ   표. 뒤의 글자는 걷는 자리(m 주동선, o 곁길, 빈칸 못 걸음)
--vs DIR                   같은 자리를 다른 측량과 견줘 차이만 찍는다(0.05 m보다 작으면 점)

python3 -B tests/ridge/run.py tests/ridge/read.py --out SURVEY --map a --grid -60 -56 64 -16 4 2
"""
import argparse
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from peek import height, mark  # noqa: E402
from quick import load  # noqa: E402


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--vs', type=Path)
    p.add_argument('--map', required=True)
    p.add_argument('--grid', type=float, nargs=6, required=True, metavar=('X0', 'Z0', 'X1', 'Z1', 'DX', 'DZ'))
    p.add_argument('--digits', type=int, default=1)
    a = p.parse_args()
    info, H, state = load(a.out, a.map)
    other = load(a.vs, a.map) if a.vs else None
    x0, z0, x1, z1, dx, dz = a.grid
    xs, zs = np.arange(x0, x1 + 1e-6, dx), np.arange(z0, z1 + 1e-6, dz)
    wide = 5 + a.digits
    print('z\\x   ' + ''.join(f'{x:{wide + 1}.0f} ' for x in xs))
    for z in zs:
        row = []
        for x in xs:
            y = height(info, H, x, z)
            if other:
                d = y - height(other[0], other[1], x, z)
                row.append(f'{d:{wide + 1}.{a.digits}f} ' if abs(d) >= 0.05 else ' ' * wide + '. ')
            else:
                row.append(f'{y:{wide + 1}.{a.digits}f}{mark(info, state, x, z)}')
        print(f'{z:6.1f}' + ''.join(row))


if __name__ == '__main__':
    main()
