"""아트팀이 잰 서쪽 지류 265단면을 두 판의 같은 좌표에서 다시 잰다. 옛 물색(아트 레이어)과 실제 물길을 가른다.

단면의 자리와 옛 물색의 폭은 아트팀 CSV의 값 그대로다. 땅은 두 가지로 읽어 서로 맞춘다.
  격자    quick.py가 남긴 높이를 ground.gd의 height()와 같은 삼각형으로 읽은 값
  충돌면  게임이 연 맵에서 레이가 맞은 지면 조각의 높이(probe.gd)

ask     두 판의 격자와 충돌면을 잰다. Godot은 한 번에 하나만 뜬다
report  숫자를 내고 단면마다 한 줄인 CSV와 JSON을 남긴다

python3 -B tests/river/run.py tests/hydro/sections.py ask --old ../review/control/game --new ../review/j2/game --csv CSV --work WORK
python3 -B tests/river/run.py tests/hydro/sections.py report --csv CSV --work WORK --out docs/hydro/sections
"""
import argparse
import csv
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE.parent / 'river'))
sys.path.insert(0, str(HERE))
from quick import CELL, survey  # noqa: E402
from water import WALK, Site  # noqa: E402
import probe  # noqa: E402

LOW, HIGH, STEP = -5.0, 16.0, 0.05  # 단면선에서 재는 구간과 간격. 양수가 옛 물색 쪽이다
FINE = 0.01  # 아트팀이 마른 폭을 잰 간격
OLD, NEW = '기준', '이번'


def stations(path):
    with open(path, encoding='utf-8') as f:
        return [{k: float(v) for k, v in row.items()} for row in csv.DictReader(f)]


def spot(row, side):
    return row['axis_x'] + row['normal_x'] * side, row['axis_z'] + row['normal_z'] * side


def aside(row, x, z):
    """단면선 위의 자리"""
    return (x - row['axis_x']) * row['normal_x'] + (z - row['axis_z']) * row['normal_z']


def offsets():
    return [LOW + STEP * k for k in range(round((HIGH - LOW) / STEP) + 1)]


def points(rows):
    out = [(r['wet_x'], r['wet_z']) for r in rows] + [(r['trail_x'], r['trail_z']) for r in rows]
    return out + [spot(r, s) for r in rows for s in offsets()]


def slope(site, x, z):
    """이 자리 삼각형의 기울기(탄젠트). height()와 같은 면이다."""
    gx, gz = (x - site.x0) / CELL, (z - site.z0) / CELL
    i, k = int(gx), int(gz)
    fx, fz = gx - i, gz - k
    a, b, c, d = (float(site.H[k + dk, i + di]) for dk, di in ((0, 0), (0, 1), (1, 0), (1, 1)))
    if abs(a - d) <= abs(b - c):
        dx, dz = (b - a, d - b) if fx >= fz else (d - c, c - a)
    else:
        dx, dz = (b - a, c - a) if fx + fz <= 1 else (d - c, d - b)
    return math.hypot(dx, dz) / CELL


def creases(site, pts):
    """꺾은선이 삼각형의 모서리를 지나는 자리마다 [길이, x, z, 높이]. 그 사이의 땅은 곧으므로 오르막이 빠짐없이 잡힌다."""
    out, run = [], 0.0
    for (ax, az), (bx, bz) in zip(pts, pts[1:]):
        long = math.hypot(bx - ax, bz - az)
        if long < 1e-9:
            continue
        cuts = {0.0, 1.0}
        for a, b, o in ((ax, bx, site.x0), (az, bz, site.z0)):
            for n in range(math.ceil((min(a, b) - o) / CELL - 1e-9), math.floor((max(a, b) - o) / CELL + 1e-9) + 1):
                if abs(b - a) > 1e-12:
                    cuts.add((o + n * CELL - a) / (b - a))
        # 칸의 두 대각선. x-z와 x+z가 칸 크기의 배수인 줄이다
        for sign in (-1, 1):
            p, q = ax - site.x0 + sign * (az - site.z0), bx - site.x0 + sign * (bz - site.z0)
            for n in range(math.ceil(min(p, q) / CELL - 1e-9), math.floor(max(p, q) / CELL + 1e-9) + 1):
                if abs(q - p) > 1e-12:
                    cuts.add((n * CELL - p) / (q - p))
        for t in sorted(t for t in cuts if -1e-12 <= t <= 1 + 1e-12):
            x, z = ax + (bx - ax) * t, az + (bz - az) * t
            if not out or run + long * t - out[-1][0] > 1e-7:
                out.append([run + long * t, x, z, site.height(x, z)])
        run += long
    return out


def climbs(rows, least=0.002):
    """내려가는 차례의 표본에서 이어서 오르는 구간들. [(오른 높이, 처음, 끝)] 큰 것부터."""
    out, start = [], None
    for a, b in zip(rows, rows[1:]):
        if b[3] > a[3] + 1e-7:
            start = start or a
        elif start:
            out.append((a[3] - start[3], start, a))
            start = None
    if start:
        out.append((rows[-1][3] - start[3], start, rows[-1]))
    return sorted((c for c in out if c[0] >= least), key=lambda c: -c[0])


def ask(a):
    rows = stations(a.csv)
    for name, source in ((OLD, a.old), (NEW, a.new)):
        run = survey(Path(source).resolve(), a.work / name, ['d'])
        if run.returncode:
            print(run.stdout[-3000:])
        got = probe.ask(source, 'd', points(rows))
        (a.work / f'{name}.jsonl').write_text(''.join(json.dumps(r, ensure_ascii=False) + '\n' for r in got), encoding='utf-8')
        print(name, len(got), '점')


class Build:
    """한 판의 격자와 충돌면."""

    def __init__(self, work, name, rows):
        self.site, self.name = Site(work / name, 'd'), name
        got = [json.loads(line) for line in (work / f'{name}.jsonl').read_text(encoding='utf-8').splitlines()]
        n, m = len(rows), len(offsets())
        self.wet, self.trail = got[:n], got[n:2 * n]
        self.lines = [got[2 * n + k * m:2 * n + (k + 1) * m] for k in range(n)]
        spots = points(rows)
        # 격자, height(), 레이가 서로 얼마나 다른가. 벽의 충돌면 뒤로 파고든 땅은 레이가 못 맞힐 수 있어 따로 센다
        self.same = max(abs(self.site.height(*p) - g[0]) for p, g in zip(spots, got))
        self.ray = max(abs(g[1] - g[0]) for g in got if g[1] is not None)
        self.blind = sum(g[1] is None for g in got)
        self.over = sorted({i for g in got for i in g[6]})

    def kind(self, key):
        return self.site.floors[key]['kind'] if key in self.site.floors else ''


def channel(site, streams, x, z):
    """가장 가까운 물길 단면. (평면 거리, 물길 id, 골바닥 x, z, 골바닥 고도, 물길을 따라 잰 길이)"""
    best = None
    for key, rows in streams.items():
        for s, b in rows:
            bx, bz = s[1] + s[4] * b[0], s[3] + s[5] * b[0]
            d = math.hypot(bx - x, bz - z)
            if best is None or d < best[0]:
                best = (d, key, bx, bz, b[1], s[0])
    return best


def dry_width(site, row, low, high):
    """아트팀의 마른 폭. 길 설계선 안에서 물색을 벗어나고 40도 이하인 자리가 가장 길게 이어진 폭"""
    best = run = 0.0
    k = 0
    while low + k * FINE <= high + 1e-9:
        run = run + FINE if slope(site, *spot(row, low + k * FINE)) <= WALK else 0.0
        best, k = max(best, run), k + 1
    return best


def report(a):
    rows = stations(a.csv)
    builds = {name: Build(a.work, name, rows) for name in (OLD, NEW)}
    old, new = builds[OLD], builds[NEW]
    book = dict(stations=len(rows), chain_m=rows[-1]['chain_m'], builds={})
    print(f"단면 {len(rows)}개, {rows[-1]['chain_m']:.2f} m")
    for name, b in builds.items():
        diff = [w[1] - t[1] for w, t in zip(b.wet, b.trail)]
        top = max(range(len(diff)), key=lambda k: diff[k])
        kinds = {}
        for w in b.wet:
            kinds[f'{w[5] or "길 밖"}({b.kind(w[5]) or "-"})'] = kinds.get(f'{w[5] or "길 밖"}({b.kind(w[5]) or "-"})', 0) + 1
        info = dict(grid_vs_height_m=b.same, ray_vs_height_m=b.ray, unseen=b.blind, over=b.over, above=sum(d > 0 for d in diff), above_max=max(diff), above_at=top,
                    below_max=min(diff), old_paint_on=kinds)
        book['builds'][name] = info
        print(f"[{name}] 격자와 height()의 차이 {b.same:.1e} m, 레이와 height()의 차이 {b.ray:.1e} m, 레이가 못 본 점 {b.blind}, 위를 가린 조각 {b.over}")
        print(f"   옛 물색 중심이 흙길 중심보다 높은 단면 {info['above']}/{len(rows)}, 최대 {info['above_max'] * 100:.2f} cm (단면 {top}), 가장 낮은 곳 {info['below_max'] * 100:.2f} cm")
        print(f"   옛 물색 중심이 놓인 바닥 {kinds}")
    book['csv'] = dict(wet=max(abs(w[1] - r['wet_ground_y']) for w, r in zip(old.wet, rows)), trail=max(abs(t[1] - r['trail_ground_y']) for t, r in zip(old.trail, rows)))
    print(f"아트팀 CSV의 고도와 [{OLD}]의 충돌면이 어긋난 최대값: 물색 {book['csv']['wet']:.1e} m, 흙길 {book['csv']['trail']:.1e} m")
    widths = [dry_width(old.site, r, r['dry_low_m'], r['dry_high_m']) for r in rows]
    n = min(range(len(widths)), key=lambda k: widths[k])
    book['dry_old'] = dict(min=widths[n], at=n, worst_gap=max(abs(w - r['dry_width_m']) for w, r in zip(widths, rows)))
    print(f"[{OLD}] 물색 밖 마른 폭의 최소 {widths[n]:.2f} m (단면 {n}), CSV와의 최대 차이 {book['dry_old']['worst_gap']:.3f} m")

    # 실제 물길. 이번 판의 stream 바닥에서 골바닥을 찾아 같은 단면의 흙길과 견준다
    streams = {k: [(s, new.site.bed(s)) for s in new.site.down(k)] for k in new.site.streams}
    out, seen = [], []
    for k, r in enumerate(rows):
        near = channel(new.site, streams, r['trail_x'], r['trail_z'])
        line = [(s, g) for s, g in zip(offsets(), new.lines[k])]
        cross = [(s, g) for s, g in line if new.kind(g[5]) == 'stream']  # 이 단면선이 물길을 지나는 자리
        low = min(cross, key=lambda p: p[1][1]) if cross else None
        seen.append((near, low))
        w0, t0, w1, t1 = old.wet[k], old.trail[k], new.wet[k], new.trail[k]
        out.append(dict(station=k, chain_m=r['chain_m'], old_paint_x=r['wet_x'], old_paint_z=r['wet_z'], trail_x=r['trail_x'], trail_z=r['trail_z'],
                        c999_paint_y=round(w0[1], 4), c999_trail_y=round(t0[1], 4), c999_paint_minus_trail=round(w0[1] - t0[1], 4), c999_floor=w0[5],
                        now_paint_y=round(w1[1], 4), now_trail_y=round(t1[1], 4), now_paint_minus_trail=round(w1[1] - t1[1], 4), now_floor=w1[5],
                        now_kind=new.kind(w1[5]), channel=near[1], channel_away_m=round(near[0], 2), channel_x=round(near[2], 2), channel_z=round(near[3], 2),
                        channel_bed_y=round(near[4], 3), trail_minus_bed_m=round(t1[1] - near[4], 3),
                        line_cross_m=round(low[0], 2) if low else '', line_floor=low[1][5] if low else '', line_bed_y=round(low[1][1], 3) if low else ''))
    drop = sorted(r['trail_minus_bed_m'] for r in out)
    apart = sorted(r['channel_away_m'] for r in out)
    book['channel'] = dict(trail_minus_bed=[drop[0], drop[len(drop) // 2], drop[-1]], away=[apart[0], apart[len(apart) // 2], apart[-1]], under=sum(d <= 0 for d in drop),
                           crossed=sum(s[1] is not None for s in seen), ids=sorted({s[0][1] for s in seen}))
    moved = [abs(n[1] - o[1]) for n, o in zip(new.trail, old.trail)]
    book['trail_moved_m'] = dict(max=max(moved), median=sorted(moved)[len(moved) // 2])
    print(f"[{NEW}] 가장 가까운 실제 물길 {book['channel']['ids']}: 흙길 중심에서 {apart[0]:.1f}~{apart[-1]:.1f} m, 흙길이 골바닥보다 {drop[0]:.2f}~{drop[-1]:.2f} m 높다(가운데값 {drop[len(drop) // 2]:.2f}),"
          f" 물길보다 낮은 단면 {book['channel']['under']}, 단면선이 물길을 지나는 단면 {book['channel']['crossed']}")
    print(f"흙길 중심의 고도가 두 판에서 달라진 폭: 가운데값 {book['trail_moved_m']['median']:.3f} m, 최대 {book['trail_moved_m']['max']:.3f} m")

    # 국소 오르막. 아트팀이 적은 두 점을 먼저 확인하고, 물길마다 가운데 줄과 가장 낮은 줄에서 다시 찾는다
    book['uphill'] = {}
    for name, b in builds.items():
        p, q = (13.5, 12.595), (13.061, 13.061)
        ys = [b.site.height(*v) for v in (p, q)]
        here = b.site.on(*p)
        info = dict(spot=[[*p, ys[0]], [*q, ys[1]], ys[1] - ys[0]], spot_floors=[f'{k}({b.kind(k)})' for k in here], streams={})
        print(f"[{name}] ({p[0]}, {p[1]}) {ys[0]:.3f} → ({q[0]}, {q[1]}) {ys[1]:.3f}: {(ys[1] - ys[0]) * 100:+.2f} cm, 놓인 바닥 {info['spot_floors']}")
        for key in b.site.streams:
            down = b.site.down(key)
            middle = [(s[1], s[3]) for s in down]
            lows = [(s[1] + s[4] * v[0], s[3] + s[5] * v[0]) for s, v in ((s, b.site.bed(s)) for s in down)]
            trace = [(p[0], p[2]) for p in b.site.info['floors'][key]['trace']]
            trace = trace if b.site.height(*trace[0]) >= b.site.height(*trace[-1]) else trace[::-1]
            row = {}
            for title, pts in (('선언한 가운데 줄', trace), ('가운데 줄 1 m', middle), ('가장 낮은 줄', lows)):
                found = climbs(creases(b.site, pts))
                row[title] = [[round(c[0] * 100, 2), [round(v, 3) for v in c[1][1:]], [round(v, 3) for v in c[2][1:]]] for c in found[:6]]
            info['streams'][key] = row
            tell = ' | '.join(f"{t}: " + (', '.join(f'{c[0]} cm ({c[1][0]:.1f}, {c[1][1]:.1f})' for c in v[:4]) or '없음') for t, v in row.items())
            print(f'   {key} {tell}')
        book['uphill'][name] = info
    a.out.parent.mkdir(parents=True, exist_ok=True)
    with open(a.out.with_suffix('.csv'), 'w', encoding='utf-8', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(out[0]))
        w.writeheader()
        w.writerows(out)
    a.out.with_suffix('.json').write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    print(a.out.with_suffix('.csv'), a.out.with_suffix('.json'))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['ask', 'report'])
    p.add_argument('--old', type=Path)
    p.add_argument('--new', type=Path)
    p.add_argument('--csv', type=Path, required=True)
    p.add_argument('--work', type=Path, required=True)
    p.add_argument('--out', type=Path)
    a = p.parse_args()
    a.csv, a.work = a.csv.resolve(), a.work.resolve()
    a.work.mkdir(parents=True, exist_ok=True)
    {'ask': ask, 'report': report}[a.what](a)


if __name__ == '__main__':
    main()
