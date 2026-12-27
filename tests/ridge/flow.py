"""높이 격자에 물을 놓아 어디로 가서 어디에 고이는지, 물길로 적은 바닥이 끝까지 내려가는지 잰다.

quick.py가 남긴 격자만 읽는다. 게임을 열지 않고 맵도 고치지 않는다. 격자는 1.5 m라 그보다 좁은 틈은 없는 것으로 본다.

../river/tests/river/flow.py에서 가져와 --sink만 더했다.

--drop    한 자리에서 물을 놓는다. 가장 낮은 이웃으로 내려가고, 갇히면 넘칠 때까지 채운 뒤 넘친 쪽으로 잇는다.
          --deep보다 깊이 고여야 넘치는 자리에서는 멈추고 막힘으로 적는다.
--sink    X Z R. 바위틈으로 스미게 둔 배수구. 물이 R m 안의 가장 낮은 칸에 닿아 멈출 때만 배수구로 적는다.
          지나가다 원에 들어온 것은 세지 않으므로, 배수구보다 낮은 자리로 새면 그대로 드러난다.
--course  바닥 하나를 따라가며 골바닥(가로 단면에서 가장 낮은 자리)의 높이와 거슬러 넘어야 하는 턱을 적는다.

python3 -B tests/ridge/run.py tests/ridge/flow.py --out SURVEY --map a --drop -25.5 -185 --sink 39 -38 3 --course a_f28 a_f29
"""
import argparse
import heapq
import json
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from peek import height, mark  # noqa: E402
from quick import CELL, load  # noqa: E402

AROUND = [(i, j) for i in (-1, 0, 1) for j in (-1, 0, 1) if i or j]


def cell(info, x, z):
    bx, bz = info['bounds'][:2]
    return round((z - bz) / CELL), round((x - bx) / CELL)


def spot(info, c):
    return info['bounds'][0] + c[1] * CELL, info['bounds'][1] + c[0] * CELL


def escape(H, start):
    """start에 고인 물이 처음 넘치는 길. (지나는 칸, 수면 높이)이고 맵 끝에 닿으면 마지막 칸이 None이다."""
    h, w = H.shape
    came, queue, count = {start: None}, [(float(H[start]), 0, start)], 0
    while queue:
        up, _, c = heapq.heappop(queue)
        if H[c] < H[start] - 1e-4:
            break
        for i, j in AROUND:
            n = (c[0] + i, c[1] + j)
            if not (0 <= n[0] < h and 0 <= n[1] < w):
                return back(came, c) + [None], up
            if n not in came:
                came[n] = c
                count += 1
                heapq.heappush(queue, (max(up, float(H[n])), count, n))
    return back(came, c), up


def back(came, c):
    out = []
    while c is not None:
        out.append(c)
        c = came[c]
    return out[::-1]


def spill(info, H, start, deep=1.0, sink=None):
    """start에서 놓은 물의 자취 [(칸, 수면)]와 웅덩이 [(칸, 깊이)], 끝의 상태. sink는 (x, z, 반경)이다."""
    c = cell(info, *start)
    path, ponds = [(c, float(H[c]))], []
    while True:
        c = path[-1][0]
        near = [(c[0] + i, c[1] + j) for i, j in AROUND]
        near = [n for n in near if 0 <= n[0] < H.shape[0] and 0 <= n[1] < H.shape[1]]
        if len(near) < 8:
            return path, ponds, '맵 끝'
        # 가장 가파른 쪽. 대각선은 그만큼 멀다
        n = max(near, key=lambda n: (H[c] - H[n]) / math.hypot(n[0] - c[0], n[1] - c[1]))
        if H[n] < H[c] - 1e-4:
            path.append((n, float(H[n])))
            continue
        here = spot(info, c)
        if sink and math.hypot(here[0] - sink[0], here[1] - sink[1]) <= sink[2]:
            return path, ponds, '배수구'
        out, up = escape(H, c)
        need = up - float(H[c])
        if need > 0.02:
            ponds.append((c, need))
        if need > deep:
            path.append((out[-2] if out[-1] is None else out[-1], up))
            return path, ponds, '막힘'
        if out[-1] is None:
            return path, ponds, '맵 끝'
        path += [(k, max(up, float(H[k]))) for k in out[1:]]


def bed(info, H, floor, margin=0.0):
    """바닥의 길이 방향 표본. (길이, 가운데 x, z, 적은 고도, 골바닥 x, z, 골바닥 고도)"""
    trace, wide = info['floors'][floor]['trace'], info['floors'][floor]['rows']
    out = []
    for n, p in enumerate(trace):
        a, b = trace[max(n - 1, 0)], trace[min(n + 1, len(trace) - 1)]
        long = math.hypot(b[0] - a[0], b[2] - a[2]) or 1.0
        left = ((b[2] - a[2]) / long, -(b[0] - a[0]) / long)
        near = min(wide, key=lambda r: math.hypot(r[0] - p[0], r[2] - p[2]))
        best, side = None, -near[5] - margin
        while side <= near[4] + margin:
            x, z = p[0] + left[0] * side, p[2] + left[1] * side
            y = float(height(info, H, x, z))
            if best is None or y < best[2]:
                best = (x, z, y)
            side += 0.5
        out.append((p[3], p[0], p[2], p[1], *best))
    return out


def rising(rows, column=6):
    """아래로 흐르는 물이 거슬러 넘어야 하는 턱. [(깊이, 고인 자리의 길이, 턱의 길이)] 깊은 것부터."""
    out, high, at, worst, deep = [], -math.inf, 0.0, 0.0, None
    for row in reversed(rows):  # 하류에서 상류로 가며 지금까지 만난 가장 높은 턱을 끌고 올라간다
        y = row[column]
        if y >= high:
            if deep is not None:
                out.append((round(worst, 2), round(deep, 1), round(at, 1)))
            high, at, worst, deep = y, row[0], 0.0, None
        elif high - y > worst:
            worst, deep = high - y, row[0]
    if deep is not None:
        out.append((round(worst, 2), round(deep, 1), round(at, 1)))
    return sorted(out, reverse=True)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--drop', type=float, nargs=2, action='append', default=[], metavar=('X', 'Z'))
    p.add_argument('--deep', type=float, default=1.0, help='이보다 깊이 고여야 넘치면 막힌 것으로 본다')
    p.add_argument('--sink', type=float, nargs=3, metavar=('X', 'Z', 'R'), help='물이 스미게 둔 배수구')
    p.add_argument('--every', type=float, default=15.0, help='자취를 적는 간격(m)')
    p.add_argument('--course', nargs='+', default=[])
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    info, H, state = load(a.out, a.map)
    book = dict(map=a.map, drops=[], courses={})
    for x, z in a.drop:
        path, ponds, end = spill(info, H, (x, z), a.deep, a.sink)
        run, last, shown, line = 0.0, None, -1e9, []
        for c, up in path:
            px, pz = spot(info, c)
            run += math.hypot(px - last[0], pz - last[1]) if last else 0.0
            last = (px, pz)
            line.append([round(px, 1), round(float(H[c]), 2), round(pz, 1), round(up, 2)])
            if run - shown >= a.every or c == path[-1][0]:
                print(f'  {run:6.1f} m ({px:7.1f},{pz:7.1f}) 땅 {H[c]:7.2f} 고임 {up - H[c]:4.2f} {mark(info, state, px, pz)}')
                shown = run
        deep = [(tuple(round(v, 1) for v in spot(info, c)), round(d, 2)) for c, d in ponds if d >= 0.15]
        print(f'({x:g}, {z:g})에서 {run:.0f} m 가서 {end}. 깊은 웅덩이 {deep or "없음"}')
        book['drops'].append(dict(at=[x, z], end=end, metres=round(run, 1), path=line, ponds=deep))
    for key in a.course:
        rows = bed(info, H, key)
        down = rows[0][6] >= rows[-1][6]
        if not down:  # 거꾸로 적은 바닥은 뒤집어 내려가는 쪽으로 본다
            rows = [(rows[-1][0] - r[0], *r[1:]) for r in rows[::-1]]
        ups = rising(rows)
        print(f'{key} {info["floors"][key]["kind"]} {rows[-1][0]:.1f} m {"" if down else "(거꾸로 적음) "}'
              f'골바닥 {rows[0][6]:.2f} -> {rows[-1][6]:.2f}, 거슬러 넘는 턱(깊이, 고인 자리, 턱의 자리) {ups[:4] or "없음"}')
        book['courses'][key] = dict(metres=round(rows[-1][0], 1), start=round(rows[0][6], 2), end=round(rows[-1][6], 2),
                                    reversed=not down, rises=ups[:6])
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
