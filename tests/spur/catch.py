"""골마다 비를 받는 면적을 잰다. quick.py가 남긴 1.5 m 격자만 읽는다.

1 m보다 얕은 웅덩이는 채우고(priority-flood) 그보다 깊은 구덩이에서는 물이 끝난 것으로 본다. 칸마다 가장 가파른 이웃으로
물을 넘긴 뒤, 적은 자리의 원(--near) 안을 지나는 물이 어느 칸들에 떨어진 비인지 거슬러 세어 넓이로 적는다.
맵 밖의 산에서 들어오는 물은 세지 않는다. 상시수인지 아닌지는 이 수로 정해지지 않는다. 골끼리 견주는 자다.

python3 -B tests/spur/run.py tests/spur/catch.py --out SURVEY --map f --at 이름 X Z ...
"""
import argparse
import heapq
import json
import math
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from quick import CELL, load  # noqa: E402

AROUND = [(i, j) for i in (-1, 0, 1) for j in (-1, 0, 1) if i or j]
LIFT = 0.0005  # 채운 웅덩이가 넘치는 쪽으로 기울게 칸마다 더하는 높이


def pour(H, sinks):
    """맵 가장자리와 sinks로만 물이 나간다고 놓고 나머지 웅덩이를 채운 높이."""
    h, w = H.shape
    out, seen, queue = H.astype(np.float64).copy(), np.zeros(H.shape, dtype=bool), []
    for k in range(h):
        for i in range(w):
            if k in (0, h - 1) or i in (0, w - 1) or (k, i) in sinks:
                seen[k, i] = True
                heapq.heappush(queue, (out[k, i], k, i))
    while queue:
        up, k, i = heapq.heappop(queue)
        for dk, di in AROUND:
            n = (k + dk, i + di)
            if 0 <= n[0] < h and 0 <= n[1] < w and not seen[n]:
                seen[n] = True
                out[n] = max(out[n], up + LIFT)
                heapq.heappush(queue, (out[n], *n))
    return out


def fill(H, deep=1.0):
    """deep보다 얕은 웅덩이만 채운다. 그보다 깊은 자리는 물이 거기서 끝난 것으로 보고 바닥 칸을 sinks에 적는다."""
    sinks = set()
    while True:
        F = pour(H, sinks)
        wet = F - H > deep
        if not wet.any():
            return F, sinks
        seen = np.zeros(H.shape, dtype=bool)
        for k, i in zip(*np.nonzero(wet)):
            if seen[k, i]:
                continue
            todo, low = [(k, i)], (k, i)
            seen[k, i] = True
            while todo:
                c = todo.pop()
                low = c if H[c] < H[low] else low
                for dk, di in AROUND:
                    n = (c[0] + dk, c[1] + di)
                    if 0 <= n[0] < H.shape[0] and 0 <= n[1] < H.shape[1] and wet[n] and not seen[n]:
                        seen[n] = True
                        todo.append(n)
            sinks.add((int(low[0]), int(low[1])))


def downhill(F):
    """칸마다 물을 넘겨줄 칸의 번호. 맵 가장자리에서 나가면 -1."""
    h, w = F.shape
    best, to = np.zeros(F.shape), np.full(F.shape, -1, dtype=np.int64)
    for dk, di in AROUND:
        there = np.full(F.shape, np.inf)
        k0, k1, i0, i1 = max(dk, 0), h + min(dk, 0), max(di, 0), w + min(di, 0)
        there[k0 - dk:k1 - dk, i0 - di:i1 - di] = F[k0:k1, i0:i1]
        fall = (F - there) / math.hypot(dk, di)
        ks, us = np.nonzero(fall > best)
        best[ks, us] = fall[ks, us]
        to[ks, us] = (ks + dk) * w + us + di
    return to


def upstream(to):
    out = [[] for _ in range(to.size)]
    for n, m in enumerate(to.ravel()):
        if m >= 0:
            out[m].append(n)
    return out


def basin(above, seeds):
    seen, todo = set(seeds), list(seeds)
    while todo:
        for m in above[todo.pop()]:
            if m not in seen:
                seen.add(m)
                todo.append(m)
    return seen


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--at', nargs=3, action='append', default=[], metavar=('이름', 'X', 'Z'))
    p.add_argument('--near', type=float, default=5.0, help='골바닥을 가로지르는 원의 반지름')
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    info, H, _ = load(a.out, a.map)
    F, sinks = fill(H)
    above = upstream(downhill(F))
    x0, z0 = info['bounds'][:2]
    rows = []
    for k, i in sorted(sinks):
        size = len(basin(above, [k * H.shape[1] + i])) * CELL * CELL
        print(f'물이 끝나는 구덩이 ({x0 + i * CELL:g}, {H[k, i]:.1f}, {z0 + k * CELL:g}) 모이는 비 {size:,.0f} m²')
        rows.append(dict(name='구덩이', at=[x0 + i * CELL, z0 + k * CELL], y=round(float(H[k, i]), 1), area=round(size)))
    for name, x, z in a.at:
        x, z, n = float(x), float(z), math.ceil(a.near / CELL)
        ck, ci = round((z - z0) / CELL), round((x - x0) / CELL)
        seeds = [k * H.shape[1] + i for k in range(max(ck - n, 0), min(ck + n + 1, H.shape[0]))
                 for i in range(max(ci - n, 0), min(ci + n + 1, H.shape[1]))
                 if math.hypot(x0 + i * CELL - x, z0 + k * CELL - z) <= a.near]
        found = basin(above, seeds)
        high = max(float(H.flat[m]) for m in found)
        row = dict(name=name, at=[x, z], y=round(float(H[ck, ci]), 1), area=round(len(found) * CELL * CELL), top=round(high))
        rows.append(row)
        print(f"{name:14} ({x:g}, {row['y']:g}, {z:g}) 집수면적 {row['area']:>7,} m²  가장 높은 곳 {row['top']} m")
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(rows, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
