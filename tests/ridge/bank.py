"""옛 길의 가장자리를 재고, 그 안쪽에 새 물길을 앉힐 가운데 줄을 낸다.

바닥 하나의 바깥 비탈은 수십 m 뒤의 산까지 자르거나 되살린다. 새 물길의 바깥 가장자리가 옛 가장자리와 같은 자리,
같은 각도면 산은 그대로다. 그래서 새 물길은 옛 폭 안에 앉히고 바깥 비탈을 옛 값에서 베낀다.

inset   옛 바닥의 한쪽 가장자리에서 안으로 --half만큼 들어온 줄. 제어점마다 [x, z], 옛 고도, 옛 각도
over    새 바닥의 가장자리가 옛 바닥들의 가장자리보다 얼마나 밖으로 나갔는가. 양수면 산을 새로 깎는다

python3 -B tests/ridge/run.py tests/ridge/bank.py inset --out OLD --map a --floor a_f7 --side left --half 1.5
python3 -B tests/ridge/run.py tests/ridge/bank.py over --out NEW --vs OLD --map a --floor a_f29 --side right
"""
import argparse
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from water import Site  # noqa: E402

TOE = 0.75  # ground.gd의 TOE. 사면은 적은 폭보다 이만큼 밖에서 솟는다


def normals(rows):
    """표본마다 왼쪽 단위벡터. 앞뒤 선분의 한가운데 방향을 쓴다."""
    out = []
    for n in range(len(rows)):
        a, b = rows[max(n - 1, 0)], rows[min(n + 1, len(rows) - 1)]
        long = math.hypot(b[0] - a[0], b[2] - a[2]) or 1.0
        out.append(((b[2] - a[2]) / long, -(b[0] - a[0]) / long))
    return out


def rims(site, key, side):
    """[길이, 가장자리 x, z, 고도, 적은 폭, 각도, 바깥 방향 x, z]"""
    rows = site.floors[key]['rows']
    sign, wide, tilt = (1, 4, 6) if side == 'left' else (-1, 5, 7)
    out, run = [], 0.0
    for n, (r, left) in enumerate(zip(rows, normals(rows))):
        if n:
            run += math.hypot(r[0] - rows[n - 1][0], r[2] - rows[n - 1][2])
        ux, uz = left[0] * sign, left[1] * sign
        far = r[wide] + TOE
        out.append((run, r[0] + ux * far, r[2] + uz * far, r[1], r[wide], r[tilt], ux, uz))
    return out


def inset(site, a):
    print(f'{a.floor} {a.side} 가장자리에서 {a.half + TOE:.2f} m 안쪽')
    print(' 길이   가운데 x       z     옛 고도  옛 폭  옛 각도   옛 가장자리')
    last = -1e9
    for run, x, z, y, wide, tilt, ux, uz in rims(site, a.floor, a.side):
        if run - last < a.every - 1e-6:
            continue
        last = run
        far = a.half + TOE
        print(f'{run:6.1f}  {x - ux * far:8.1f} {z - uz * far:8.1f}  {y:7.2f}  {wide:5.2f}  {tilt:5.1f}   ({x:.1f}, {z:.1f})')


def over(site, a):
    old = Site(a.vs, a.map)
    print(f'{a.floor} {a.side} 가장자리가 옛 바닥 밖으로 나간 거리(양수), 가장 가까운 옛 바닥')
    last, worst = -1e9, (-math.inf, None)
    for run, x, z, y, wide, tilt, ux, uz in rims(site, a.floor, a.side):
        near = min((old.edge(k, x, z) - TOE, k) for k in old.floors)
        worst = max(worst, (near[0], (round(x, 1), round(z, 1))))
        if run - last < a.every - 1e-6:
            continue
        last = run
        print(f'{run:6.1f}  ({x:7.1f}, {z:7.1f})  고도 {y:6.2f}  각도 {tilt:4.1f}  {near[0]:+6.2f} m  {near[1]}')
    print(f'가장 많이 나간 자리 {worst[0]:+.2f} m {worst[1]}')


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('mode', choices=('inset', 'over'))
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--vs', type=Path)
    p.add_argument('--map', required=True)
    p.add_argument('--floor', required=True)
    p.add_argument('--side', choices=('left', 'right'), required=True)
    p.add_argument('--half', type=float, default=1.5)
    p.add_argument('--every', type=float, default=5.0)
    a = p.parse_args()
    site = Site(a.out, a.map)
    if len(site.floors[a.floor]['rows'][0]) < 8:
        raise SystemExit(f'측량에 각도가 없다. rows의 열 {len(site.floors[a.floor]["rows"][0])}개')
    (inset if a.mode == 'inset' else over)(site, a)


if __name__ == '__main__':
    main()
