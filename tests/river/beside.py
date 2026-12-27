"""길의 가운데 선에서 옆으로 비킨 자리를 적는다. 길 곁에 물길을 놓을 때 제어점을 고르는 데 쓴다.

왼쪽과 오른쪽은 바닥을 적은 순서로 걸을 때의 방향이다. --back이면 거꾸로 걷는 방향으로 본다.

python3 -B tests/river/beside.py --out SURVEY --map d --floor d_s2 --off -4.3 --every 10
"""
import argparse
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from water import Site  # noqa: E402


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--floor', nargs='+', required=True)
    p.add_argument('--off', type=float, nargs='+', default=[-4.3], help='왼쪽이 양수')
    p.add_argument('--every', type=float, default=10.0)
    p.add_argument('--span', type=float, nargs=2, default=[0.0, 1.0])
    p.add_argument('--back', action='store_true')
    a = p.parse_args()
    site = Site(a.out, a.map)
    for key in a.floor:
        rows = site.stations(key)
        total = rows[-1][0]
        sign = -1.0 if a.back else 1.0
        print(f'{key} {site.floors[key]["kind"]} {total:.1f} m')
        shown = -1e9
        for s in rows:
            if not a.span[0] * total <= s[0] <= a.span[1] * total or (s[0] - shown < a.every and s is not rows[-1]):
                continue
            shown = s[0]
            spots = ' | '.join(f'({s[1] + s[4] * o * sign:.1f}, {s[3] + s[5] * o * sign:.1f}) 땅 {site.height(s[1] + s[4] * o * sign, s[3] + s[5] * o * sign):.2f}'
                               for o in a.off)
            yaw = math.degrees(math.atan2(s[5] * sign, -s[4] * sign))  # 그 방향으로 걸을 때의 시점
            print(f'  {s[0] / total:.3f} {s[0]:6.1f} m ({s[1]:7.1f}, {s[2]:6.2f}, {s[3]:7.1f}) yaw {yaw:4.0f} 폭 {s[6]:.1f}/{s[7]:.1f} -> {spots}')


if __name__ == '__main__':
    main()
