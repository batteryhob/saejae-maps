"""능선 앞부분을 고칠 때 뒷부분의 골과 틈이 제자리에 남는지 본다.

지면 생성기는 능선의 첫 점부터 잰 거리로 물골과 틈의 자리를 정한다. 앞을 고쳐 길이가 달라지면 손대지 않은 먼 하늘선까지 달라진다.
두 조사 결과에서 같은 능선의 점마다 첫 점부터의 거리를 나란히 적는다.
"""
import argparse
import json
from math import hypot
from pathlib import Path


def runs(folder, key, ridge):
    pts = json.loads((folder / f'{key}.json').read_text())['ridges'][ridge]
    out, run = [], 0.0
    for n, p in enumerate(pts):
        if n:
            run += hypot(p[0] - pts[n - 1][0], p[2] - pts[n - 1][2])
        out.append((round(p[0], 1), round(p[2], 1), round(p[1], 1), run))
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--before', type=Path, required=True)
    p.add_argument('--after', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--ridge', required=True)
    args = p.parse_args()
    one, two = runs(args.before, args.map, args.ridge), runs(args.after, args.map, args.ridge)
    old = {row[:2]: row[3] for row in one}
    print('before', f'{one[-1][3]:.1f} m', 'after', f'{two[-1][3]:.1f} m')
    for row in two:
        print(*row[:3], f'{row[3]:.1f}', f'{row[3] - old[row[:2]]:+.2f}' if row[:2] in old else 'new')


if __name__ == '__main__':
    main()
