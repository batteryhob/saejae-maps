"""물길로 적은 바닥(stream)이 끊기지 않는지, 물이 찼을 때 어디가 젖고 어디가 마른지 잰다.

quick.py가 남긴 격자와 바닥만 읽는다. 게임에는 물이 없으므로 수면은 예상값이다. 골바닥에서 --depth만큼 차고
하류로 갈수록 높아지지 않는다고 놓은 뒤, 가로 단면에서 그보다 낮은 자리를 젖은 자리로 센다.

ends    물길마다 두 끝이 다른 물길에 닿는지, 닿지 않으면 그 자리에서 놓은 물이 어디로 가는지
wet     물길을 따라 젖는 폭과 물가의 마른 폭
cut     적은 선을 따라 자른 단면. 고도, 그 자리의 바닥, 예상 수면

../river/tests/river/water.py에서 가져왔다. 재는 법은 그대로다.

python3 -B tests/ridge/run.py tests/ridge/water.py ends --out SURVEY --map a b c
python3 -B tests/ridge/run.py tests/ridge/water.py wet --out SURVEY --map a --floor a_f28
python3 -B tests/ridge/run.py tests/ridge/water.py cut --out SURVEY --map a --line -111 8 -100 -30
"""
import argparse
import json
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rework'))
from quick import CELL, load  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
import flow  # noqa: E402

DEPTH = 0.2  # 골바닥에서 수면까지. 물길의 낮은 줄이 적은 고도보다 0.42 m 낮으므로 가장자리는 0.22 m 드러난다
WALK = math.tan(math.radians(40))
FINE = 0.25  # 가로 단면의 간격
REACH = 9.0  # 물길 가운데에서 옆으로 보는 거리


class Site:
    """quick.py의 결과 한 장. 높이는 ground.gd의 height()와 같은 삼각형으로 읽는다."""

    def __init__(self, out, key):
        self.info, self.H, self.state = load(Path(out), key)
        self.key = key
        self.x0, self.z0 = self.info['bounds'][:2]
        self.floors = self.info['floors']
        self.streams = [k for k, f in self.floors.items() if f['kind'] == 'stream']

    def height(self, x, z):
        H = self.H
        gx = min(max((x - self.x0) / CELL, 0.0), H.shape[1] - 1.001)
        gz = min(max((z - self.z0) / CELL, 0.0), H.shape[0] - 1.001)
        i, k = int(gx), int(gz)
        fx, fz = gx - i, gz - k
        a, b, c, d = float(H[k, i]), float(H[k, i + 1]), float(H[k + 1, i]), float(H[k + 1, i + 1])
        if abs(a - d) <= abs(b - c):
            return a + (b - a) * fx + (d - b) * fz if fx >= fz else a + (d - c) * fx + (c - a) * fz
        if fx + fz <= 1.0:
            return a + (b - a) * fx + (c - a) * fz
        return d + (c - d) * (1 - fx) + (b - d) * (1 - fz)

    def edge(self, key, x, z):
        """바닥의 가장자리까지. 안쪽은 음수다. schema.gd의 _probe()와 같다."""
        f = self.floors[key]
        if f['kind'] == 'pad':
            poly, best, odd = f['poly'], math.inf, False
            for a, b in zip(poly, poly[1:] + poly[:1]):
                best = min(best, away(x, z, a[0], a[1], b[0], b[1])[0])
                if (a[1] > z) != (b[1] > z) and x < a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]):
                    odd = not odd
            return -best if odd else best
        best = math.inf
        for a, b in zip(f['rows'], f['rows'][1:]):
            far, t, side = away(x, z, a[0], a[2], b[0], b[2])
            n = 4 if side > 0 else 5
            best = min(best, far - (a[n] + (b[n] - a[n]) * t))
        return best

    def on(self, x, z, kinds=None):
        """이 자리를 폭 안에 둔 바닥들. 깊이 든 순서다."""
        found = [(self.edge(k, x, z), k) for k, f in self.floors.items() if kinds is None or f['kind'] in kinds]
        return [k for e, k in sorted(found) if e <= 0]

    def stations(self, key, step=1.0):
        """길을 따라 step마다 [길이, x, 적은 고도, z, 왼쪽 단위벡터 x, z, 왼쪽 폭, 오른쪽 폭]."""
        rows, out, run = self.floors[key]['rows'], [], 0.0
        for a, b in zip(rows, rows[1:]):
            long = math.hypot(b[0] - a[0], b[2] - a[2])
            left = ((b[2] - a[2]) / long, -(b[0] - a[0]) / long)
            n = max(1, round(long / step))
            for k in range(n + (b is rows[-1])):
                t = k / n
                out.append([run + long * t, a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t,
                            *left, a[4] + (b[4] - a[4]) * t, a[5] + (b[5] - a[5]) * t])
            run += long
        return out

    def down(self, key):
        """내려가는 순서의 단면들. 거꾸로 적은 물길은 뒤집는다."""
        rows = self.stations(key)
        if self.bed(rows[0])[1] < self.bed(rows[-1])[1]:
            total = rows[-1][0]
            rows = [[total - r[0], r[1], r[2], r[3], -r[4], -r[5], r[7], r[6]] for r in rows[::-1]]
        return rows

    def bed(self, s):
        """단면에서 가장 낮은 자리. (가운데에서 왼쪽으로 잰 거리, 고도)"""
        best, side = (0.0, math.inf), -s[7]
        while side <= s[6] + 1e-6:
            y = self.height(s[1] + s[4] * side, s[3] + s[5] * side)
            if y < best[1]:
                best = (side, y)
            side += FINE
        return best

    def surface(self, key, depth=DEPTH, last=None):
        """물길을 따라 내려가며 [단면, 골바닥, 수면]. last는 물을 받는 쪽의 수면이다."""
        rows = [(s, self.bed(s)) for s in self.down(key)]
        up, out = last if last is not None else -math.inf, []
        for s, b in reversed(rows):
            up = max(up, b[1] + depth)
            out.append((s, b, up))
        return out[::-1]

    def shore(self, s, b, up):
        """수면 up이 닿는 양쪽 끝과, 거기서 이어지는 마른 자리의 폭. [왼쪽 물가, 왼쪽 마른 폭, 오른쪽 물가, 오른쪽 마른 폭]"""
        out = []
        for sign in (1, -1):
            side = b[0]
            while abs(side - b[0]) < REACH and self.height(s[1] + s[4] * side, s[3] + s[5] * side) < up:
                side += sign * FINE
            wet, before = side, self.height(s[1] + s[4] * side, s[3] + s[5] * side)
            while abs(side - wet) < 12.0:
                y = self.height(s[1] + s[4] * (side + sign * FINE), s[3] + s[5] * (side + sign * FINE))
                if abs(y - before) > WALK * FINE * 1.02 or y < up:
                    break
                side, before = side + sign * FINE, y
            out += [wet, abs(side - wet)]
        return out


def away(x, z, ax, az, bx, bz):
    """선분까지의 거리, 선분 위의 자리, 왼쪽이면 양수"""
    vx, vz = bx - ax, bz - az
    t = min(max(((x - ax) * vx + (z - az) * vz) / max(vx * vx + vz * vz, 1e-9), 0.0), 1.0)
    px, pz = x - ax - vx * t, z - az - vz * t
    return math.hypot(px, pz), t, px * vz - pz * vx


def ends(site):
    """물길마다 두 끝. 위쪽 끝은 수원, 아래쪽 끝은 배출이다."""
    out = []
    for key in site.streams:
        rows = site.down(key)
        for name, s in (('위', rows[0]), ('아래', rows[-1])):
            b = site.bed(s)
            near = sorted((site.edge(k, s[1], s[3]), k) for k in site.streams if k != key)
            row = dict(floor=key, end=name, at=[round(s[1], 1), round(b[1], 2), round(s[3], 1)],
                       wide=round(s[6] + s[7], 1), on=[k for k in site.on(s[1], s[3]) if k != key])
            if near and near[0][0] <= 0.5:
                row['joins'] = near[0][1]
            else:
                row['next'] = [near[0][1], round(near[0][0], 1)] if near else None
                if name == '아래':
                    path, ponds, end = flow.spill(site.info, site.H, (s[1], s[3]), 1.0)
                    run, last, floors = 0.0, None, []
                    for c, _ in path:
                        x, z = flow.spot(site.info, c)
                        run += math.hypot(x - last[0], z - last[1]) if last else 0.0
                        last = (x, z)
                        here = [k for k in site.on(x, z) if k != key]
                        for k in here[:1]:
                            if k not in floors:
                                floors.append(k)
                        if here and site.floors[here[0]]['kind'] == 'stream' and run > 3:
                            break
                    row['spills'] = dict(metres=round(run, 1), over=floors, to=[round(v, 1) for v in last], end=end,
                                         pond=round(max([d for _, d in ponds], default=0.0), 2))
            out.append(row)
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['ends', 'wet', 'cut'])
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', nargs='+', required=True)
    p.add_argument('--floor', nargs='+', default=[])
    p.add_argument('--depth', type=float, default=DEPTH)
    p.add_argument('--every', type=float, default=10.0)
    p.add_argument('--line', type=float, nargs=4, action='append', default=[], metavar=('X0', 'Z0', 'X1', 'Z1'))
    p.add_argument('--step', type=float, default=1.0)
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    book = {}
    for key in a.map:
        site = Site(a.out, key)
        if a.what == 'ends':
            book[key] = ends(site)
            for r in book[key]:
                tail = f"이어짐 {r['joins']}" if 'joins' in r else f"끊김. 가까운 물길 {r['next']}"
                if 'spills' in r:
                    s = r['spills']
                    tail += f" | 물은 {s['metres']} m 가서 {s['to']}, 지나는 바닥 {s['over']}, 고임 {s['pond']}, {s['end']}"
                print(f"{r['floor']:7} {r['end']:2} {r['at']} 폭 {r['wide']} 겹친 바닥 {r['on']} {tail}")
        for floor in a.floor if a.what == 'wet' else []:
            shown, rows = -1e9, []
            for s, b, up in site.surface(floor, a.depth):
                left, dry_l, right, dry_r = site.shore(s, b, up)
                rows.append((s[0], left - right, dry_l, dry_r, up - b[1]))
                if s[0] - shown >= a.every:
                    shown = s[0]
                    print(f'{floor} {s[0]:6.1f} m ({s[1]:7.1f},{s[3]:7.1f}) 골바닥 {b[1]:6.2f} 수면 {up:6.2f} 젖은 폭 {left - right:4.1f}'
                          f' 마른 폭 왼쪽 {dry_l:4.1f} 오른쪽 {dry_r:4.1f} 겹친 바닥 {[k for k in site.on(s[1], s[3]) if k != floor]}')
            wide = sorted(r[1] for r in rows)
            best = sorted(max(r[2], r[3]) for r in rows)
            thin = [round(r[0]) for r in rows if max(r[2], r[3]) < 1.2]
            print(f'{floor} 젖은 폭 {wide[0]:.1f}~{wide[-1]:.1f} 가운데값 {wide[len(wide) // 2]:.1f}, 넓은 쪽 마른 폭 {best[0]:.1f}~{best[-1]:.1f}'
                  f' 가운데값 {best[len(best) // 2]:.1f}, 1.2 m보다 좁은 자리 {len(thin)}/{len(rows)} {thin[:12]}, 가장 깊은 고임 {max(r[4] for r in rows):.2f}')
            book[floor] = dict(wet=[wide[0], wide[len(wide) // 2], wide[-1]], dry=[best[0], best[len(best) // 2], best[-1]],
                               thin=len(thin), rows=len(rows))
        for x0, z0, x1, z1 in a.line:
            long = math.hypot(x1 - x0, z1 - z0)
            n = max(1, round(long / a.step))
            print(f'단면 ({x0:g},{z0:g}) - ({x1:g},{z1:g}) {long:.1f} m')
            for k in range(n + 1):
                x, z = x0 + (x1 - x0) * k / n, z0 + (z1 - z0) * k / n
                print(f'  {long * k / n:5.1f} m ({x:7.1f},{z:7.1f}) {site.height(x, z):7.2f} {flow.mark(site.info, site.state, x, z)} {site.on(x, z)}')
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
