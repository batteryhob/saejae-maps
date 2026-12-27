"""quick.py가 남긴 자취에서 바닥 길이를 읽는다. 입력 계획의 from, to가 두 빌드에서 같은 자리를 가리키는지 본다."""
import argparse
import json
from pathlib import Path


def at(steps, share):
    end = steps[-1][3]
    return min(steps, key=lambda p: abs(p[3] - share * end))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, action='append', required=True, help='quick.py의 --out. 둘을 주면 나란히 적는다')
    p.add_argument('--map', required=True)
    p.add_argument('--floor', help='이 바닥에서 --at 비율의 자리를 찍는다')
    p.add_argument('--at', type=float, nargs='+', default=[])
    args = p.parse_args()
    books = [json.loads((o / f'{args.map}.json').read_text())['floors'] for o in args.out]
    if args.floor:
        for o, book in zip(args.out, books):
            steps = book[args.floor]['trace']
            print(o, args.floor, f'{steps[-1][3]:.2f} m')
            for share in args.at:
                x, y, z, run = at(steps, share)
                print(f'  {share:.3f} -> ({x:.2f}, {y:.2f}, {z:.2f}) {run:.2f} m')
        return
    for key in sorted({k for b in books for k in b}):
        row = [f"{b[key]['trace'][-1][3]:8.2f}" if key in b and b[key]['trace'] else '       -' for b in books]
        mark = '' if len(set(row)) == 1 else '  *'
        print(key, *row, mark)


if __name__ == '__main__':
    main()
