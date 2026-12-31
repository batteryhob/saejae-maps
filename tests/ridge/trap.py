"""뛰거나 떨어져서는 가지만 걸어서도 뛰어서도 벽을 타서도 돌아오지 못하는 자리를 맵 전체에서 찾는다. 높이 격자만 본다.

가는 쪽은 tests/rework/flood.py로 후하게 번진다(수평 3 m 안에서 1.25 m까지 뛰고, 떨어지고 미끄러지고, 벽을 오르내린다).
돌아오는 쪽은 박하게 본다. 40도 이하의 칸을 걷고, 1.5 m 안에서 1.0 m까지만 뛰고, 떨어지고, 벽은 오르내린다.
큰 바위는 보지 않는다. 그래서 바위로 막은 자리도 나온다. 그 바위가 정말 막는지는 tests/river/leap.py로 몸을 던져 확인한다.

../river/tests/river/trap.py에서 가져왔다. 재는 법은 그대로다.

python3 -B tests/ridge/run.py tests/ridge/trap.py --out SURVEY --map a --json OUT
"""
import argparse
from collections import deque
import json
import math
from pathlib import Path
import sys

import numpy as np
from scipy.ndimage import label

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
from flood import CELL, flood, strip_cells, trail, walkable  # noqa: E402
from water import Site  # noqa: E402

BACK = 1.0  # 돌아올 때 뛰어오르는 높이. 게임의 1.2 m보다 낮게 본다


def slide(ok, mid, c):
    """가파른 칸에서 가장 낮은 이웃을 따라 걸을 수 있는 칸까지."""
    h, w = ok.shape
    for _ in range(200):
        if ok[c]:
            return c
        ring = [(c[0] + i, c[1] + j) for i in (-1, 0, 1) for j in (-1, 0, 1) if 0 <= c[0] + i < h and 0 <= c[1] + j < w]
        low = min(ring, key=lambda r: mid[r])
        if low == c:
            return None
        c = low
    return None


def back(info, heights, went, start):
    """went 가운데 start로 돌아올 수 있는 칸. 간 칸마다 박한 이동의 목적지를 적고 거꾸로 번진다."""
    ok = walkable(heights)
    mid = (heights[:-1, :-1] + heights[:-1, 1:] + heights[1:, :-1] + heights[1:, 1:]) / 4
    h, w = ok.shape
    x0, z0 = info['bounds'][:2]
    into, falls = {}, {}

    def edge(a, b):
        into.setdefault(b, []).append(a)
    for key in info['walls']:
        foot, top = strip_cells(info, key, -info['walls'][key]['apron'], -1), strip_cells(info, key, 1, 10)
        # 발치 한 칸이면 붙고 꼭대기 한 칸이면 내려온다. 칸마다 다 잇지 않고 벽마다 한 점을 거친다
        for c in foot & went.keys():
            edge(c, ('foot', key))
        for c in top & went.keys():
            edge(c, ('top', key))
            edge(('foot', key), c)
        for c in foot & went.keys():
            edge(('top', key), c)
    for link in info['links'].values():
        a, b = ((int((q[2] - z0) / CELL), int((q[0] - x0) / CELL)) for q in link[:2])
        edge(a, b)
        edge(b, a)
    for c in went:
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                n = (c[0] + i, c[1] + j)
                if not (i or j) or not (0 <= n[0] < h and 0 <= n[1] < w):
                    continue
                if ok[n] and mid[n] - mid[c] <= BACK:
                    edge(c, n)
                elif not ok[n] and mid[n] <= mid[c] + BACK:
                    if n not in falls:
                        falls[n] = slide(ok, mid, n)
                    if falls[n]:
                        edge(c, falls[n])
    home = (int((start[1] - z0) / CELL), int((start[0] - x0) / CELL))
    seen, queue = {home}, deque([home])
    while queue:
        c = queue.popleft()
        for a in into.get(c, ()):
            if a not in seen:
                seen.add(a)
                queue.append(a)
    return seen, mid


def traps(site, least=2.0):
    info, H = site.info, site.H
    x, _, z = info['props'].get('start', {}).get('pos') or next(p['pos'] for p in info['props'].values() if p['kind'] in ('start', 'portal'))
    went, mid = flood(info, H, (x, z))
    home, _ = back(info, H, went, (x, z))
    lost = np.zeros(mid.shape, bool)
    for c in went:
        lost[c] = c not in home
    names, count = label(lost, np.ones((3, 3), int))
    out = []
    for n in range(1, count + 1):
        k, i = np.nonzero(names == n)
        area = len(k) * CELL ** 2
        if area < least:
            continue
        low = int(np.argmin(mid[k, i]))
        at = (int(k[low]), int(i[low]))
        px, pz = info['bounds'][0] + (at[1] + .5) * CELL, info['bounds'][1] + (at[0] + .5) * CELL
        way = trail(info, went, at, mid)
        gate = next((p for p, q in zip(way[::-1], way[-2::-1]) if (int((q[2] - info['bounds'][1]) / CELL), int((q[0] - info['bounds'][0]) / CELL)) in home), way[-1])
        out.append(dict(m2=round(area, 1), low=[round(px, 1), round(float(mid[at]), 1), round(pz, 1)],
                        x=[round(info['bounds'][0] + float(i.min()) * CELL, 1), round(info['bounds'][0] + float(i.max() + 1) * CELL, 1)],
                        z=[round(info['bounds'][1] + float(k.min()) * CELL, 1), round(info['bounds'][1] + float(k.max() + 1) * CELL, 1)],
                        enter=list(gate), on=site.on(px, pz)))
    return sorted(out, key=lambda r: -r['m2'])


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, nargs='+', required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--least', type=float, default=2.0, help='이보다 작은 자리는 버린다(m²)')
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    book = {}
    for folder in a.out:
        rows = book[folder.name] = traps(Site(folder, a.map), a.least)
        print(f'{folder.name}: {len(rows)}곳')
        for r in rows:
            print(f'   {r["m2"]:7.1f} m² 가장 낮은 자리 {tuple(r["low"])} x {r["x"]} z {r["z"]} 들어간 자리 {tuple(r["enter"])} {r["on"]}')
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
