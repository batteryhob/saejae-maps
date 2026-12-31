"""길을 걷는 동안 어떤 점이 언제 화면에 드는지 높이 격자에서 잰다. 설계를 고르는 데 쓰고, 마지막 판정은 게임 카메라로 한다.

카메라는 걷는 쪽을 보고 몸 뒤 5.45 m, 발바닥 위 2.27 m에 둔다. pitch -8°에서 게임이 놓은 값이다(views.gd의 기록).
화각은 세로 65°, 16:9라 가로는 좌우 48.6°다. 가림은 지면 격자와 데이터의 큰 바위만 본다. 벽의 돌출부와 식생은 보지 않는다.

--walk   걷는 선. 바닥 id나 x,z 목록. 바닥은 --from, --to로 길이를 자르고 --back으로 거꾸로 걷는다
--look   볼 것. 바닥 id(물길이면 5 m마다 한 점, 골바닥에서 0.3 m 위)나 p:x:y:z
한 줄에 한 자리씩 적는다. 걷는 쪽에서 몇 도 돌려야 화면 한가운데 오는지, 화면 안인지, 가렸는지.

../river/tests/river/sight.py에서 가져왔다. 재는 법은 그대로다.

python3 -B tests/ridge/run.py tests/ridge/sight.py --out SURVEY --map c --walk c_f1 --from 140 --to 225 --look c_f4 p:-41:82.6:-297
"""
import argparse
import math
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from water import Site  # noqa: E402

BEHIND, ABOVE, PITCH = 5.447, 2.265, math.radians(-8)
TALL = math.tan(math.radians(32.5))
WIDE = TALL * 16 / 9


def grid_height(site, xs, zs):
    """여러 점의 지면 높이. ground.gd의 height()와 같은 삼각형이다."""
    H = site.H
    gx = np.clip((xs - site.x0) / 1.5, 0, H.shape[1] - 1.001)
    gz = np.clip((zs - site.z0) / 1.5, 0, H.shape[0] - 1.001)
    i, k = gx.astype(int), gz.astype(int)
    u, v = gx - i, gz - k
    a, b, c, d = H[k, i], H[k, i + 1], H[k + 1, i], H[k + 1, i + 1]
    one = np.where(u >= v, a + (b - a) * u + (d - b) * v, a + (d - c) * u + (c - a) * v)
    two = np.where(u + v <= 1, a + (b - a) * u + (c - a) * v, d + (c - d) * (1 - u) + (b - d) * (1 - v))
    return np.where(np.abs(a - d) <= np.abs(b - c), one, two)


def rocks(site):
    """바위마다 (가운데 x, z, 바닥 고도, 높이, 반지름 둘, 돌린 각도의 cos, sin)."""
    out = []
    for row in site.info['solids'].values():
        if row['kind'] == 'pine':
            continue
        sx, sy, sz = row['size']
        for x, y, z, yaw in row['at']:
            out.append((x, z, y, sy, sx / 2, sz / 2, math.cos(math.radians(yaw)), math.sin(math.radians(yaw))))
    return out


def clear(site, eye, goal, stones, spare=1.0):
    """눈에서 표적까지 트였는가. 표적 앞 spare m는 보지 않는다. (트임, 막은 자리까지의 거리)"""
    far = math.dist(eye, goal)
    n = max(2, int(far / 0.4))
    t = (np.arange(1, n) / n)
    t = t[t * far < far - spare]
    xs, ys, zs = (eye[k] + (goal[k] - eye[k]) * t for k in range(3))
    over = grid_height(site, xs, zs) - ys
    hit = np.nonzero(over > 0)[0]
    best = float(t[hit[0]] * far) if len(hit) else math.inf
    for x, z, y, tall, a, b, c, s in stones:
        u, v = (xs - x) * c - (zs - z) * s, (xs - x) * s + (zs - z) * c
        inside = (u / a) ** 2 + (v / b) ** 2 + (np.maximum(ys - y, 0) / tall) ** 2 < 1
        hit = np.nonzero(inside)[0]
        if len(hit):
            best = min(best, float(t[hit[0]] * far))
    return best == math.inf, best


def camera(foot, way):
    return (foot[0] - way[0] * BEHIND, foot[1] + ABOVE, foot[2] - way[1] * BEHIND)


def framed(eye, way, goal):
    """(걷는 쪽에서 왼쪽으로 몇 도, 화면 안인가, 화면의 가로 자리 0~1, 세로 자리 0~1)"""
    dx, dy, dz = goal[0] - eye[0], goal[1] - eye[1], goal[2] - eye[2]
    ahead, right = dx * way[0] + dz * way[1], -dx * way[1] + dz * way[0]
    turn = -math.degrees(math.atan2(right, ahead))
    deep = ahead * math.cos(PITCH) + dy * math.sin(PITCH)
    high = dy * math.cos(PITCH) - ahead * math.sin(PITCH)
    if deep <= 0.1:
        return turn, False, None, None
    u, v = right / deep / WIDE, high / deep / TALL
    return turn, abs(u) <= 1 and abs(v) <= 1, 0.5 + u / 2, 0.5 - v / 2


def line(site, text, start, end, back):
    """걷는 선의 표본 [(지나온 길이, x, 땅 고도, z)]."""
    if ',' in text:
        pts = [tuple(float(v) for v in p.split(',')) for p in text.split(';')]
    else:
        pts = [(p[0], p[2]) for p in site.info['floors'][text]['trace'] if start <= p[3] <= end]
    if back:
        pts = pts[::-1]
    out, run = [], 0.0
    for a, b in zip(pts, pts[1:]):
        long = math.hypot(b[0] - a[0], b[1] - a[1])
        n = max(1, round(long))
        out += [(run + long * k / n, a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)]
        run += long
    out.append((run, *pts[-1]))
    return [(r, x, site.height(x, z), z) for r, x, z in out]


def goals(site, text, every=5.0):
    if ':' in text:
        return [(text, tuple(float(v) for v in text.removeprefix('p:').split(':')))]
    f = site.info['floors'][text]
    if f['kind'] == 'pad':
        cx, cz = (sum(p[k] for p in f['poly']) / len(f['poly']) for k in (0, 1))
        return [(text, (cx, site.height(cx, cz) + 1, cz))]
    out, last = [], -math.inf
    for s in site.down(text):
        if s[0] - last >= every:
            last = s[0]
            side, y = site.bed(s)
            out.append((f'{text}@{s[0]:.0f}', (s[1] + s[4] * side, y + 0.3, s[3] + s[5] * side)))
    return out


def watch(site, steps, marks, ahead=4):
    """자리마다 [길이, 발 자리, 보는 쪽, [(이름, 돌릴 각도, 화면 안, 트임, 거리, 가로 자리)]]"""
    stones, out = rocks(site), []
    for n, (run, x, y, z) in enumerate(steps):
        a, b = steps[max(n - 1, 0)], steps[min(n + ahead, len(steps) - 1)]
        if n >= len(steps) - 2:
            a, b = steps[max(n - ahead, 0)], steps[-1]
        long = math.hypot(b[1] - a[1], b[3] - a[3]) or 1.0
        way = ((b[1] - a[1]) / long, (b[3] - a[3]) / long)
        eye, row = camera((x, y, z), way), []
        for key, goal in marks:
            turn, inside, u, v = framed(eye, way, goal)
            row.append((key, turn, inside, clear(site, eye, goal, stones)[0], math.dist(eye, goal), u))
        out.append((run, (x, y, z), math.degrees(math.atan2(-way[0], -way[1])), row))
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, action='append', required=True, help='quick.py의 --out. 여럿 주면 차례로 잰다')
    p.add_argument('--map', required=True)
    p.add_argument('--walk', required=True)
    p.add_argument('--from', dest='start', type=float, default=0.0)
    p.add_argument('--to', dest='end', type=float, default=math.inf)
    p.add_argument('--back', action='store_true')
    p.add_argument('--look', nargs='+', required=True)
    p.add_argument('--every', type=float, default=5.0, help='적는 간격')
    a = p.parse_args()
    for out in a.out:
        site = Site(out, a.map)
        steps = line(site, a.walk, a.start, a.end, a.back)
        print(out)
        for text in a.look:
            if ':' not in text and text not in site.info['floors']:
                print(f'  {text}: 이 후보에는 없다')
                continue
            marks = goals(site, text)
            shown, seen, last = -1e9, 0, None
            for run, foot, yaw, row in watch(site, steps, marks):
                good = [r for r in row if r[2] and r[3]]
                seen += bool(good)
                if run - shown >= a.every or bool(good) != last:
                    shown = run
                    if len(marks) == 1:
                        r = row[0]
                        print(f'  {run:6.1f} m ({foot[0]:6.1f},{foot[1]:5.1f},{foot[2]:6.1f}) yaw {yaw:6.1f} | {r[0]} 왼쪽 {r[1]:6.1f}도'
                              f' {"화면 안" if r[2] else "화면 밖"} {"트임" if r[3] else "가림"} {r[4]:.0f} m')
                    else:
                        near = min((r[4] for r in good), default=None)
                        print(f'  {run:6.1f} m ({foot[0]:6.1f},{foot[1]:5.1f},{foot[2]:6.1f}) yaw {yaw:6.1f} | {text} 화면에 드는 점 {len(good)}/{len(marks)}'
                              + (f', 가까운 것 {near:.0f} m, 왼쪽 {min(r[1] for r in good):.0f}~{max(r[1] for r in good):.0f}도' if good else '')
                              + f', 돌리면 트이는 점 {sum(r[3] for r in row)}')
                last = bool(good)
            print(f'  = {text}: {len(steps)}자리 가운데 {seen}자리에서 보인다')


if __name__ == '__main__':
    main()
