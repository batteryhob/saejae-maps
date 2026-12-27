"""두 조사의 땅을 견준다. 얼마나 파고 돋웠는지, 걷는 자리가 어디서 생기고 사라졌는지, 물길이 어느 바닥을 지나는지 잰다.

--drop을 주면 그 자리에서 놓은 물이 지나는 바닥을 두 후보에서 같은 규칙으로 센다. 물길(stream)이 아닌 바닥 위의 길이가 끊긴 몫이다.

../river/tests/river/weigh.py에서 가져왔다. 재는 법은 그대로다.

python3 -B tests/ridge/run.py tests/ridge/weigh.py --from SURVEY0 --out SURVEY1 --map a --box -240 -60 60 20 --drop -221.5 -43
"""
import argparse
import math
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from quick import CELL, REACHED, load  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
import flow  # noqa: E402
from water import Site  # noqa: E402


def route(site, start, deep=1.0):
    """놓은 물이 지나는 바닥마다의 길이와 끝 상태. 바닥이 겹치면 물길로 적은 것을 앞세운다."""
    path, ponds, end = flow.spill(site.info, site.H, start, deep)
    out, last = [], None
    for c, _ in path:
        x, z = flow.spot(site.info, c)
        here = site.on(x, z)
        wet = [k for k in here if site.floors[k]['kind'] == 'stream']
        key = (wet or here or ['맨땅'])[0]
        step = math.hypot(x - last[0], z - last[1]) if last else 0.0
        last = (x, z)
        if out and out[-1][0] == key:
            out[-1][1] += step
        else:
            out.append([key, step, (round(x, 1), round(z, 1))])
    # 한두 칸 스치는 것은 앞뒤에 붙인다
    kept = []
    for key, long, at in out:
        if kept and (long < 2.2 or kept[-1][0] == key):
            kept[-1][1] += long
        else:
            kept.append([key, long, at])
    return kept, max([d for _, d in ponds], default=0.0), end


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--from', dest='before', type=Path, required=True)
    p.add_argument('--out', type=Path, action='append', required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--box', type=float, nargs=4, metavar=('X0', 'Z0', 'X1', 'Z1'))
    p.add_argument('--drop', type=float, nargs=2, action='append', default=[], metavar=('X', 'Z'))
    a = p.parse_args()
    info, H0, S0 = load(a.before, a.map)
    bx, bz = info['bounds'][:2]
    for out in a.out:
        site = Site(out, a.map)
        H1, S1 = site.H, site.state
        rows, cols = slice(None), slice(None)
        if a.box:
            cols = slice(int((a.box[0] - bx) / CELL), int((a.box[2] - bx) / CELL))
            rows = slice(int((a.box[1] - bz) / CELL), int((a.box[3] - bz) / CELL))
        d = (H1 - H0)[rows, cols]
        cut, fill = -d[d < 0].sum() * CELL ** 2, d[d > 0].sum() * CELL ** 2
        k = np.unravel_index(np.argmin(d), d.shape)
        at = bx + ((cols.start or 0) + k[1]) * CELL, bz + ((rows.start or 0) + k[0]) * CELL
        old, new = (S0[rows, cols] & REACHED) > 0, (S1[rows, cols] & REACHED) > 0
        print(f'{out.name}: 판 흙 {cut:,.0f} m³, 돋운 흙 {fill:,.0f} m³, 가장 깊이 판 곳 {-d.min():.1f} m ({at[0]:.0f},{at[1]:.0f}), 바뀐 넓이 {(np.abs(d) > 0.1).sum() * CELL ** 2:,.0f} m²,'
              f' 걷는 자리 새로 {(new & ~old).sum() * CELL ** 2:,.0f} m² 없어짐 {(old & ~new).sum() * CELL ** 2:,.0f} m²')
        for x, z in a.drop:
            path, pond, end = route(site, (x, z))
            wet = sum(long for key, long, _ in path if site.floors.get(key, {}).get('kind') == 'stream')
            total = sum(long for _, long, _ in path)
            print(f'  ({x:g},{z:g})의 물 {total:.0f} m 가운데 물길 위 {wet:.0f} m, 끝 {end}, 가장 깊은 고임 {pond:.2f} m')
            print('    ' + ' > '.join(f'{key} {long:.0f}' for key, long, _ in path))


if __name__ == '__main__':
    main()
