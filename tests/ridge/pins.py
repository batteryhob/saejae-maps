"""걸어 닿는 땅 가운데 어디에 서면 표적의 핀이 찍히는지, 그 자리가 표적보다 얼마나 높은지 모두 센다.

지도의 안개는 10 m 칸이고, 칸의 가운데가 플레이어에게서 수평 30 m 안이면 걷힌다(src/map_root.gd의 _cells_around). 고도는 보지 않는다.
그러므로 표적이 든 칸의 가운데에서 30 m 안에 있는 걷는 칸이 곧 핀이 찍히는 자리다. 벽은 선을 따라 발치에서 꼭대기까지 매달릴 수 있다고 본다.
quick.py의 결과만 읽는다. 여우와 만남이 알려 주는 핀, 떨어지는 동안의 핀은 여기서 세지 않는다.

python3 -B tests/ridge/run.py tests/ridge/pins.py --out SURVEY --map a --target 22.5 29 -93.5 --high 20
"""
import argparse
import json
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from water import CELL, Site  # noqa: E402
from quick import REACHED  # noqa: E402

FOG, REACH = 10.0, 30.0


def cloud(site, x, z):
    """표적이 든 안개 칸의 가운데."""
    return (site.x0 + (math.floor((x - site.x0) / FOG) + 0.5) * FOG, site.z0 + (math.floor((z - site.z0) / FOG) + 0.5) * FOG)


def spots(site, centre):
    """핀이 찍히는 걷는 칸. (x, 고도, z, 바닥)"""
    out = []
    k0, i0 = (centre[1] - REACH - site.z0) / CELL, (centre[0] - REACH - site.x0) / CELL
    side = int(2 * REACH / CELL) + 2
    for k in range(max(int(k0), 0), min(int(k0) + side, site.state.shape[0])):
        for i in range(max(int(i0), 0), min(int(i0) + side, site.state.shape[1])):
            if not site.state[k, i] & REACHED:
                continue
            x, z = site.x0 + (i + 0.5) * CELL, site.z0 + (k + 0.5) * CELL
            if math.hypot(x - centre[0], z - centre[1]) <= REACH:
                out.append((x, site.height(x, z), z, (site.on(x, z) or ['바닥 밖'])[0]))
    return out


def faces(site, centre):
    """핀이 찍히는 벽의 면. (x, 발치, 꼭대기, z, 벽)"""
    out = []
    for key, wall in site.info['walls'].items():
        for a, b in zip(wall['line'], wall['line'][1:]):
            n = max(1, round(math.hypot(b[0] - a[0], b[1] - a[1])))
            for k in range(n + 1):
                p = [a[c] + (b[c] - a[c]) * k / n for c in range(4)]
                if math.hypot(p[0] - centre[0], p[1] - centre[1]) <= REACH:
                    out.append((p[0], p[2], p[3], p[1], key))
    return out


def scan(site, target, high):
    centre = cloud(site, target[0], target[2])
    book = dict(target=list(target), fog=list(centre), floors={}, high=[], walls={})
    for x, y, z, key in spots(site, centre):
        up = y - target[1]
        row = book['floors'].setdefault(key, dict(m2=0.0, low=math.inf, top=-math.inf, at=None))
        row['m2'] += CELL * CELL
        row['low'] = min(row['low'], up)
        if up > row['top']:
            row['top'], row['at'] = up, [round(x, 1), round(y, 1), round(z, 1)]
        if up > high:
            book['high'].append([round(x, 1), round(y, 1), round(z, 1), key])
    for x, foot, top, z, key in faces(site, centre):
        row = book['walls'].setdefault(key, dict(top=-math.inf, at=None))
        if top - target[1] > row['top']:
            row['top'], row['at'] = round(top - target[1], 1), [round(x, 1), round(top, 1), round(z, 1)]
    for row in book['floors'].values():
        row.update(low=round(row['low'], 1), top=round(row['top'], 1))
    return book


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True, help='quick.py의 --out')
    p.add_argument('--map', required=True)
    p.add_argument('--target', type=float, nargs=3, action='append', required=True, metavar=('X', 'Y', 'Z'))
    p.add_argument('--high', type=float, default=20.0, help='이보다 높은 자리는 따로 센다')
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    site, books = Site(a.out, a.map), []
    for target in a.target:
        book = scan(site, target, a.high)
        books.append(book)
        print(f"표적 {tuple(target)} 안개 칸 가운데 ({book['fog'][0]:g}, {book['fog'][1]:g})")
        for key, row in sorted(book['floors'].items(), key=lambda r: -r[1]['top']):
            print(f"  {key:10} {row['m2']:7.1f} m²  표적보다 {row['low']:+6.1f} ~ {row['top']:+6.1f} m, 가장 높은 자리 {row['at']}")
        for key, row in book['walls'].items():
            print(f"  벽 {key:8} 꼭대기 {row['top']:+6.1f} m {row['at']}")
        print(f"  {a.high:g} m 넘게 높은 걷는 땅 {len(book['high']) * CELL * CELL:.1f} m² {book['high'][:6]}")
    if a.json:
        a.json.parent.mkdir(parents=True, exist_ok=True)
        a.json.write_text(json.dumps(books, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
