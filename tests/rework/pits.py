"""들어가면 되돌아 나오지 못할 듯한 자리를 높이 격자에서 추린다. 전후 두 조사를 주면 나란히 적는다.

높이 격자의 칸을 flood.py와 같은 규칙으로 잇는다. 걷기와 뛰어오르기는 수평 3 m, 위로 1.25 m까지이고, 가파른 칸으로 나가면 가장 낮은
이웃을 따라 미끄러진다. 급사면 둘 사이에 끼면 게임이 디딘 것으로 보므로(player.gd) 그 칸에서도 다시 뛴다. 시작점에서 닿는 칸 가운데
시작점으로 돌아가는 길이 없는 칸을 모아 적는다. 의심할 자리만 고르는 도구다. 게임에서는 비탈 사이 골을 뛰어 오르기도 하므로 실제로 갇히는지는
escape.py가 엔진에서 정한다.
"""
import argparse
from collections import deque
import math
from pathlib import Path

import numpy as np

from flood import HOP, JUMP, strip_cells, walkable
from quick import CELL, load


def graph(info, H):
    ok = walkable(H)
    mid = (H[:-1, :-1] + H[:-1, 1:] + H[1:, :-1] + H[1:, 1:]) / 4
    h, w = ok.shape
    ring = [(i, j) for i in (-1, 0, 1) for j in (-1, 0, 1)]
    hops = [(i, j) for i in range(-HOP, HOP + 1) for j in range(-HOP, HOP + 1) if i or j]
    rest = {}

    def slide(p):
        """가파른 칸에서 미끄러져 멈추는 칸."""
        path = []
        while not ok[p] and p not in rest:
            path.append(p)
            near = [(p[0] + i, p[1] + j) for i, j in ring if 0 <= p[0] + i < h and 0 <= p[1] + j < w]
            q = min(near, key=lambda c: mid[c])
            if q == p or len(path) > 400:
                break
            p = q
        end = rest.get(p, p)
        for c in path:
            rest[c] = end
        return end

    def steps(c):
        for i, j in hops:
            n = (c[0] + i, c[1] + j)
            if 0 <= n[0] < h and 0 <= n[1] < w and mid[n] - mid[c] <= JUMP:
                yield n if ok[n] else slide(n)

    jumps = {}
    for key, wall in info['walls'].items():
        foot, top = (strip_cells(info, key, a, b) for a, b in ((-wall['apron'], -1), (1, 10)))
        for a, b in ((foot, top), (top, foot)):
            goal = {c for c in b if 0 <= c[0] < h and 0 <= c[1] < w and ok[c]}
            for c in a:
                jumps.setdefault(c, set()).update(goal)
    bx, bz = info['bounds'][:2]
    cell = lambda x, z: (int((z - bz) / CELL), int((x - bx) / CELL))
    for link in info['links'].values():
        a, b = cell(link[0][0], link[0][2]), cell(link[1][0], link[1][2])
        jumps.setdefault(a, set()).add(b)
        jumps.setdefault(b, set()).add(a)
    return ok, mid, steps, jumps, cell


def traps(info, H, start):
    ok, mid, steps, jumps, cell = graph(info, H)
    first = cell(*start)
    back, seen, queue = {}, {first}, deque([first])
    while queue:
        c = queue.popleft()
        for n in {*steps(c), *jumps.get(c, ())}:
            back.setdefault(n, set()).add(c)
            if n not in seen:
                seen.add(n)
                queue.append(n)
    home, queue = {first}, deque([first])
    while queue:
        for n in back.get(queue.popleft(), ()):
            if n not in home:
                home.add(n)
                queue.append(n)
    lost = seen - home
    groups = []
    while lost:
        first = lost.pop()
        group, queue = [first], deque([first])
        while queue:
            c = queue.popleft()
            for i in range(-3, 4):
                for j in range(-3, 4):
                    n = (c[0] + i, c[1] + j)
                    if n in lost:
                        lost.discard(n)
                        group.append(n)
                        queue.append(n)
        source = [(c, a) for c in group for a in back[c] if a in home]
        groups.append((group, source))
    return ok, mid, seen, sorted(groups, key=lambda g: -len(g[0]))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, action='append', required=True, help='quick.py의 --out')
    p.add_argument('--maps', nargs='+', required=True)
    p.add_argument('--top', type=int, default=12)
    p.add_argument('--lips', action='store_true', help='빠져 드는 턱을 모두 적는다')
    a = p.parse_args()
    for key in a.maps:
        for out in a.out:
            info, H, _ = load(out, key)
            ok, mid, seen, groups = traps(info, H, START[key])
            bx, bz = info['bounds'][:2]
            at = lambda c: (round(bx + (c[1] + .5) * CELL, 1), round(float(mid[c]), 1), round(bz + (c[0] + .5) * CELL, 1))
            stand = sum(1 for g, _ in groups for c in g if ok[c])
            print(f'{key} {out.name}: 닿는 칸 {len(seen):,}, 되돌아오지 못하는 자리 {len(groups)}곳 {sum(len(g) for g, _ in groups)}칸 (설 수 있는 칸 {stand})')
            for group, source in groups[:a.top]:
                low = min(group, key=lambda c: mid[c])
                lip = min(source, key=lambda s: mid[s[1]] - mid[s[0]]) if source else None
                print(f'   {len(group):4d}칸  바닥 {at(low)}' + (f'  들어오는 턱 {at(lip[1])} → {at(lip[0])}' if lip else ''))
                if a.lips:
                    print('        ', *sorted({tuple(round(v) for v in at(s)) for _, s in source}))


# 첫 입구의 x, z. A와 D는 시작점, 나머지는 앞 맵에서 드는 문
START = dict(a=(0, -3), b=(2.2, 24), c=(0, 6), d=(95, 246), e=(72, 268), f=(-50, 94))

if __name__ == '__main__':
    main()
