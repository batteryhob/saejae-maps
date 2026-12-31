"""있는 길의 한쪽 가장자리를 따라 나란한 길이나 물길을 놓을 때 쓸 제어점을 셈해 적는다. 맵은 고치지 않는다.

곡선을 눈으로 옮겨 적으면 굽이마다 두 길이 겹치거나 벌어지고, 가파른 구간에서 높이가 어긋난다.
quick.py가 남긴 길의 표본(2.5 m 간격)에서 옆으로 나간 자리와 그 자리의 고도를 읽어 data의 pts 꼴로 낸다.

python3 -B tests/river/bank.py --out SURVEY --map d --floor d_f1 --side left --half 1.6 --drop 0.45 --from 110 --to 190 --every 9
"""
import argparse
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from quick import load  # noqa: E402


def lane(rows, side, half, gap=0.0, width=None):
    """표본마다 옆으로 나간 자리 [x, y, z, 길이, 가운데에서 나간 거리]. 법선은 앞뒤 표본을 이은 방향에서 잰다.
    width는 있는 길의 그쪽 폭을 바꿔 셈할 때 준다."""
    out = []
    for n, r in enumerate(rows):
        a, b = rows[max(n - 1, 0)], rows[min(n + 1, len(rows) - 1)]
        long = math.hypot(b[0] - a[0], b[2] - a[2]) or 1.0
        left = ((b[2] - a[2]) / long, -(b[0] - a[0]) / long)
        way = 1 if side == 'left' else -1
        off = (width if width is not None else r[4] if side == 'left' else r[5]) + half + gap
        out.append([r[0] + left[0] * off * way, r[1], r[2] + left[1] * off * way, r[3], off])
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--floor', required=True)
    p.add_argument('--side', choices=['left', 'right'], required=True, help='적은 방향으로 갈 때의 왼쪽, 오른쪽')
    p.add_argument('--half', type=float, default=1.6, help='새 길의 반폭')
    p.add_argument('--gap', type=float, default=0.0, help='두 가장자리 사이. 겹치려면 음수')
    p.add_argument('--width', type=float, help='있는 길의 그쪽 폭. 비우면 적힌 폭')
    p.add_argument('--drop', type=float, default=0.45, help='옆 길보다 낮은 높이')
    p.add_argument('--from', dest='start', type=float, default=0.0)
    p.add_argument('--to', dest='end', type=float, default=math.inf)
    p.add_argument('--every', type=float, default=10.0)
    p.add_argument('--slope', type=float, nargs=2, default=[62, 62])
    p.add_argument('--reverse', action='store_true', help='거꾸로 적는다')
    a = p.parse_args()
    info, _, _ = load(a.out, a.map)
    rows = info['floors'][a.floor]['rows']
    found = [r for r in lane(rows, a.side, a.half, a.gap, a.width) if a.start - 1e-6 <= r[3] <= a.end + 1e-6]
    keep, last = [], -math.inf
    for n, r in enumerate(found):
        if r[3] - last >= a.every or n == len(found) - 1:
            if n == len(found) - 1 and keep and r[3] - last < a.every * 0.5:
                keep.pop()
            keep.append(r)
            last = r[3]
    for r in keep:
        print(f'  {a.floor} {r[3]:6.1f} m -> ({r[0]:7.1f}, {r[1] - a.drop:6.2f}, {r[2]:7.1f}) 가운데에서 {r[4]:.1f} m')
    if a.reverse:
        keep = keep[::-1]
    print('[' + ', '.join(f'[{r[0]:.1f}, {r[1] - a.drop:.2f}, {r[2]:.1f}, {a.half:g}, {a.half:g}, {a.slope[0]:g}, {a.slope[1]:g}]' for r in keep) + ']')


if __name__ == '__main__':
    main()
