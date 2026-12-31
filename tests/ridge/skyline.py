"""한 자리의 카메라에서 방위마다 무엇이 겹쳐 보이는지 높이 격자로 적는다. 어디를 깎거나 세워야 뒤가 열리는지 고를 때 쓴다.

카메라는 sight.py와 같은 기본 시점이다. 방위는 북쪽 0, 서쪽이 양수다(게임의 yaw).
한 방위의 줄은 가까운 면부터 [거리 m, 땅 고도, 올려다보는 각도]이고, 앞의 면보다 위로 드러난 면만 남긴다.
벽의 돌출부와 식생은 보지 않는다. 고르는 데만 쓰고 판정은 게임 카메라로 한다.

python3 -B tests/ridge/run.py tests/ridge/skyline.py --out SURVEY --map c --at 25 -146 --yaw 6 --from 20 --to 60 --step 4
"""
import argparse
import math
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from sight import ABOVE, BEHIND, grid_height  # noqa: E402
from water import Site  # noqa: E402


def layers(site, eye, yaw, far, least=1.0):
    """드러난 면의 [처음 거리, 끝 거리, 끝의 땅 고도, 아래 각, 위 각]."""
    t = np.arange(1.0, far, 0.5)
    dx, dz = -math.sin(math.radians(yaw)), -math.cos(math.radians(yaw))
    xs, zs = eye[0] + dx * t, eye[2] + dz * t
    inside = (xs > site.x0 + 2) & (zs > site.z0 + 2) & (xs < site.x0 + (site.H.shape[1] - 2) * 1.5) \
        & (zs < site.z0 + (site.H.shape[0] - 2) * 1.5)
    t, xs, zs = t[inside], xs[inside], zs[inside]
    ys = grid_height(site, xs, zs)
    up = np.degrees(np.arctan2(ys - eye[1], t))
    high = np.maximum.accumulate(up)
    shown = np.concatenate([[True], up[1:] >= high[:-1]])
    out, start = [], None
    for n in range(len(t)):
        if shown[n] and start is None:
            start = n
        if start is not None and (n + 1 == len(t) or not shown[n + 1]):
            low = high[start - 1] if start else -90.0
            if up[n] - low >= least:
                out.append((t[start], t[n], ys[n], low, up[n], xs[n], zs[n]))
            start = None
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--at', type=float, nargs='+', required=True, help='발 자리 x z, 또는 x z y')
    p.add_argument('--yaw', type=float, required=True, help='카메라가 보는 방위')
    p.add_argument('--from', dest='start', type=float, default=-48.0, help='가운데에서 왼쪽이 양수')
    p.add_argument('--to', dest='end', type=float, default=48.0)
    p.add_argument('--step', type=float, default=6.0)
    p.add_argument('--far', type=float, default=400.0)
    p.add_argument('--least', type=float, default=1.0)
    a = p.parse_args()
    site = Site(a.out, a.map)
    x, z = a.at[:2]
    y = a.at[2] if len(a.at) > 2 else site.height(x, z)
    way = -math.sin(math.radians(a.yaw)), -math.cos(math.radians(a.yaw))
    eye = (x - way[0] * BEHIND, y + ABOVE, z - way[1] * BEHIND)
    print(f'발 ({x:g}, {y:.1f}, {z:g}) 눈 ({eye[0]:.1f}, {eye[1]:.1f}, {eye[2]:.1f}) 기본 시점의 위 끝 +24.5°, 아래 끝 -40.5°')
    turn = a.start
    while turn <= a.end + 1e-6:
        rows = layers(site, eye, a.yaw + turn, a.far, a.least)
        print(f'  왼쪽 {turn:5.1f}° (방위 {a.yaw + turn:6.1f}): ' + ' | '.join(
            f'{r[0]:.0f}~{r[1]:.0f} m 땅 {r[2]:.0f} {r[3]:.0f}→{r[4]:.0f}° ({r[5]:.0f},{r[6]:.0f})' for r in rows))
        turn += a.step


if __name__ == '__main__':
    main()
