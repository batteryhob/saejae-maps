"""높이 격자에서 걷기, 뛰어오르기, 떨어지기, 벽 타기로 어디까지 가는지 넉넉하게 번진다.

걸을 수 있는 칸은 두 삼각형이 모두 40도 이하인 칸이다. 뛰어오르기는 수평 3 m 안에서 1.25 m까지로 실제(1.2 m)보다 후하게 본다.
한쪽으로만 내려가는 길을 거슬러 오를 수 있는지, 치마를 건너뛰는 길이 생겼는지를 여기서 먼저 거른다.
"""
import argparse
from collections import deque
import json
import math
from pathlib import Path

import numpy as np

from quick import CELL, load

JUMP, HOP = 1.25, 2


def walkable(heights):
    a, b = heights[:-1, :-1], heights[:-1, 1:]
    c, d = heights[1:, :-1], heights[1:, 1:]
    lim = math.tan(math.radians(40.0))
    flat = []
    for dx, dz in (((b - a), (c - a)), ((d - c), (d - b)), ((b - a), (d - b)), ((d - c), (c - a))):
        flat.append(np.hypot(dx, dz) / CELL <= lim + 1e-6)
    return flat[0] & flat[1] & flat[2] & flat[3]


def strip_cells(info, key, near=0.0, far=0.0):
    """벽의 발치 띠와 꼭대기 띠에 드는 칸. 앞뒤는 벽선에서 잰 거리다."""
    line = info['walls'][key]['line']
    bx, bz = info['bounds'][:2]
    out = set()
    for a, b in zip(line, line[1:]):
        long = math.hypot(b[0] - a[0], b[1] - a[1])
        dx, dz = (b[0] - a[0]) / long, (b[1] - a[1]) / long
        for i in range(int(long) + 1):
            k = near
            while k <= far:
                x, z = a[0] + dx * i + dz * k, a[1] + dz * i - dx * k
                out.add((int((z - bz) / CELL), int((x - bx) / CELL)))
                k += 1.0
    return out


def flood(info, heights, start, block=(), climbs=True, start_y=None):
    ok = walkable(heights)
    mid = (heights[:-1, :-1] + heights[:-1, 1:] + heights[1:, :-1] + heights[1:, 1:]) / 4
    bx, bz = info['bounds'][:2]
    cell = lambda x, z: (int((z - bz) / CELL), int((x - bx) / CELL))
    shut = np.zeros_like(ok)
    for x, z, r in block:
        c = cell(x, z)
        n = int(r / CELL) + 1
        for i in range(-n, n + 1):
            for j in range(-n, n + 1):
                if math.hypot(i, j) * CELL <= r:
                    shut[c[0] + i, c[1] + j] = True
    ok &= ~shut
    jumps = {}
    for key in info['walls'] if climbs else ():
        foot = strip_cells(info, key, -info['walls'][key]['apron'], -1)
        top = strip_cells(info, key, 1, 10)
        for c in foot:
            jumps.setdefault(c, set()).update(top)
        for c in top:
            jumps.setdefault(c, set()).update(foot)
    for link in info['links'].values():
        a, b = cell(link[0][0], link[0][2]), cell(link[1][0], link[1][2])
        jumps.setdefault(a, set()).add(b)
        jumps.setdefault(b, set()).add(a)
    h, w = ok.shape
    seen, queue = {}, deque()
    s = cell(*start)
    seen[s] = None
    queue.append(s)
    while queue:
        c = queue.popleft()
        near = []
        for i in range(-HOP, HOP + 1):
            for j in range(-HOP, HOP + 1):
                if i or j:
                    near.append((c[0] + i, c[1] + j))
        # 떨어지기: 가파른 칸으로 나가면 가장 낮은 이웃을 따라 걸을 수 있는 칸까지 미끄러진다
        for n in near:
            if not (0 <= n[0] < h and 0 <= n[1] < w) or n in seen or shut[n]:
                continue
            if mid[n] - mid[c] <= JUMP:
                if ok[n]:
                    seen[n] = c
                    queue.append(n)
                else:
                    p, trail = n, 0
                    while not ok[p] and trail < 200:
                        ring = [(p[0] + i, p[1] + j) for i in (-1, 0, 1) for j in (-1, 0, 1)
                                if 0 <= p[0] + i < h and 0 <= p[1] + j < w]
                        q = min(ring, key=lambda r: mid[r])
                        if q == p or shut[q]:
                            break
                        p, trail = q, trail + 1
                    if ok[p] and p not in seen:
                        seen[p] = c
                        queue.append(p)
        for n in jumps.get(c, ()):
            if n not in seen and 0 <= n[0] < h and 0 <= n[1] < w and ok[n]:
                seen[n] = c
                queue.append(n)
    return seen, mid


def trail(info, seen, c, mid):
    bx, bz = info['bounds'][:2]
    out = []
    while c is not None:
        out.append((round(bx + (c[1] + .5) * CELL, 1), round(float(mid[c]), 1), round(bz + (c[0] + .5) * CELL, 1)))
        c = seen[c]
    return out[::-1]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--start', type=float, nargs=2, required=True, help='x z')
    p.add_argument('--block', type=float, nargs=3, action='append', default=[], help='x z 반지름. 지날 수 없다고 본다')
    p.add_argument('--no-climb', action='store_true')
    p.add_argument('--goal', type=float, nargs=2, action='append', required=True, help='x z')
    p.add_argument('--trail', action='store_true')
    args = p.parse_args()
    info, heights, _ = load(args.out, args.map)
    seen, mid = flood(info, heights, args.start, args.block, not args.no_climb)
    bx, bz = info['bounds'][:2]
    for x, z in args.goal:
        c = (int((z - bz) / CELL), int((x - bx) / CELL))
        hit = c in seen
        print(f'({x:g}, {z:g}) y {mid[c]:.1f}', '닿음' if hit else '닿지 않음')
        if hit and args.trail:
            print('  ', trail(info, seen, c, mid)[::3])
    print('칸', len(seen))


if __name__ == '__main__':
    main()
