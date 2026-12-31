"""quick.py가 남긴 격자에서 상자 하나 안의 걷는 바닥 넓이를 읽는다. 조사 둘을 주면 나란히 적는다.

python3 -B tests/rework/area.py --out 전 --out 후 --map f --box 20 -115 200 60
"""
import argparse
from pathlib import Path

from quick import CELL, load, numbers


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, action='append', required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--box', type=float, nargs=4, action='append', required=True, metavar=('X0', 'Z0', 'X1', 'Z1'))
    a = p.parse_args()
    for box in a.box:
        for out in a.out:
            info, _, state = load(out, a.map)
            bx, bz = info['bounds'][:2]
            i0, i1 = (round((v - bx) / CELL) for v in (box[0], box[2]))
            k0, k1 = (round((v - bz) / CELL) for v in (box[1], box[3]))
            masks = numbers(state)[1]
            row = {name: int(masks[name][k0:k1, i0:i1].sum()) * CELL * CELL for name in ('reached', 'off', 'away', 'core6')}
            print(box, out.name, f"걷는 바닥 {row['reached']:,.2f}  주동선 밖 {row['off']:,.2f}  6 m 밖 {row['away']:,.2f}  너른 자리 {row['core6']:,.2f} m²")


if __name__ == '__main__':
    main()
