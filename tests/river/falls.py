"""물벼랑의 정면과 두 단면을 한 자로 그린다. 벽면과 땅은 게임의 충돌면에 레이를 쏘아 잰다(rays.gd).

measure  목록(cuts/*-falls.json)의 단면을 따라 위에서 아래로, 앞에서 벽으로 쏘아 맞은 자리를 적는다
draw     잰 자리, 젖은 면(지도 자료의 slick), 예상 수면, 재생에서 몸과 카메라가 지난 자리를 그린다

정면의 가로는 벽 선을 따라간 거리 u, 단면의 가로는 벽 선에서 바깥으로 나온 거리다. 세로를 늘리지 않는다.

python3 -B tests/river/run.py tests/river/falls.py measure --spec tests/river/cuts/d-falls.json --source . --out OUT.json
python3 -B tests/river/falls.py draw --spec tests/river/cuts/d-falls.json --data OUT.json --survey SURVEY \
    --run 가운데=REPLAY --shots CAPTURE --png OUT.png
"""
import argparse
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
from quick import clone  # noqa: E402

WORLD = 1


def shoot(source, key, rays, mask=WORLD, timeout=600):
    """레이마다 [x, y, z, 법선의 y, 면의 이름]이나 None."""
    with tempfile.TemporaryDirectory(prefix='river-rays-') as name:
        root = Path(name)
        clone(source, root / 'game')
        path = root / 'job.json'
        path.write_text(json.dumps(dict(map=key, rays=rays, mask=mask)))
        env = dict(os.environ, HOME=str(root / 'home'), XDG_DATA_HOME=str(root / 'home/data'), XDG_CACHE_HOME=str(root / 'home/cache'),
                   XDG_CONFIG_HOME=str(root / 'home/config'), RAYS=str(path))
        (root / 'home').mkdir()
        done = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(root / 'game'), '--script', str(HERE / 'rays.gd'), '--',
                               '--stage=' + ('1' if key in 'abc' else '2')], env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        if done.returncode or 'RAYS_DONE' not in done.stdout or 'ERROR' in done.stdout:
            raise SystemExit(done.stdout[-3000:])
        return [json.loads(line) for line in Path(str(path) + '.out').read_text().splitlines()]


class Wall:
    """벽 선. at(u, d)는 선을 따라 u, 선에서 바깥으로 d인 자리다."""

    def __init__(self, line):
        self.pts = [(p[0], p[1]) for p in line]
        self.runs, run = [], 0.0
        for a, b in zip(self.pts, self.pts[1:]):
            long = math.hypot(b[0] - a[0], b[1] - a[1])
            self.runs.append((run, long, a, ((b[0] - a[0]) / long, (b[1] - a[1]) / long)))
            run += long
        self.long = run

    def leg(self, u):
        return next((r for r in self.runs if u <= r[0] + r[1]), self.runs[-1])

    def at(self, u, d=0.0):
        run, _, a, t = self.leg(u)
        return a[0] + t[0] * (u - run) - t[1] * d, a[1] + t[1] * (u - run) + t[0] * d

    def of(self, x, z):
        """(u, d). 가장 가까운 마디의 값이다. 양 끝 마디는 바깥으로 늘여 읽는다."""
        best = None
        for n, (run, long, a, t) in enumerate(self.runs):
            s = (x - a[0]) * t[0] + (z - a[1]) * t[1]
            low, high = -1e9 if n == 0 else 0.0, 1e9 if n == len(self.runs) - 1 else long
            c = min(max(s, low), high)
            far = math.hypot(x - a[0] - t[0] * c, z - a[1] - t[1] * c)
            if best is None or far < best[0]:
                best = (far, run + c, -(x - a[0]) * t[1] + (z - a[1]) * t[0])
        return best[1], best[2]


def between(rows, y):
    """[u, y] 꺾은선에서 높이 y의 u."""
    for a, b in zip(rows, rows[1:]):
        if y <= b[1]:
            return a[0] + (b[0] - a[0]) * max(0.0, (y - a[1]) / (b[1] - a[1]))
    return rows[-1][0]


def cross(a, b, wall):
    """a에서 b로 가는 선이 벽 선과 만나는 자리."""
    n = 2000
    way = [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n + 1)]
    return min(way, key=lambda p: abs(wall.of(*p)[1]))


def walk(path, step):
    """꺾은선을 따라 step마다 (길이, x, z)."""
    out, run = [], 0.0
    for a, b in zip(path, path[1:]):
        long = math.hypot(b[0] - a[0], b[1] - a[1])
        n = max(1, round(long / step))
        out += [(run + long * k / n, a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)]
        run += long
    return out + [(run, *path[-1])]


def measure(spec, source, survey_line, out):
    wall = Wall(survey_line)
    book = {}
    for cut in spec['cuts']:
        rays, tags = [], []
        if 'path' in cut:
            # 물길을 따라 꺾은 단면. 벽은 소에서 물이 넘는 자리를 보고 쏜다
            (ax, az), (bx, bz) = cut['face']
            t = cross((ax, az), (bx, bz), wall)
            zero = next(s for s, x, z in walk(cut['path'], 0.1) if math.hypot(x - bx, z - bz) < 0.06) + math.hypot(bx - t[0], bz - t[1])
            for s, x, z in walk(cut['path'], 0.1):
                rays.append([x, 170, z, x, 20, z])
                tags.append(('ground', s - zero))
            y = cut['foot']
            while y <= cut['top'] + 1e-6:
                rays.append([ax, y, az, bx, y, bz])
                tags.append(('face', (ax, az, math.hypot(ax - t[0], az - t[1]))))
                y += 0.2
        else:
            y = cut['foot']
            while y <= cut['top'] + 1e-6:
                u = between(cut['way'], y)
                a, b = wall.at(u, 14.0), wall.at(u, -9.0)
                rays.append([a[0], y, a[1], b[0], y, b[1]])
                tags.append(('face', None))
                y += 0.2
            for u, near, far in ((cut['way'][0][0], 0.0, cut['out']), (cut['way'][-1][0], -cut['back'], 6.0)):
                for n in range(round((far - near) / 0.1) + 1):
                    d = near + n * 0.1
                    x, z = wall.at(u, d)
                    rays.append([x, 170 if u != cut['way'][0][0] else cut['foot'] + 12, z, x, 20, z])
                    tags.append(('ground', d))
        hits = shoot(source, spec['map'], rays)
        rows = []
        for (kind, far), hit, ray in zip(tags, hits, rays):
            if hit is None:
                continue
            if kind == 'ground':
                d = far
            elif far:
                d = far[2] - math.hypot(hit[0] - far[0], hit[2] - far[1])
            else:
                d = wall.of(hit[0], hit[2])[1]
            rows.append([kind, round(d, 3), hit[1], hit[4], hit[0], hit[2], hit[3]])
        book[cut['id']] = rows
        print(cut['id'], cut['name'], len(rays), '줄기', len(rows), '맞음', sorted({r[3] for r in rows}))
    out.write_text(json.dumps(book, ensure_ascii=False) + '\n')
    print(out)


def slick(source, key, wall):
    """지도 자료에서 벽의 젖은 면을 읽는다. {id: [(u, y), …]}"""
    text = (source / 'maps' / f'{key}_data.gd').read_text(encoding='utf-8')
    out = {}
    for name, body in re.findall(r'"id": "(%s_s\d+)", "poly": \[(.*?)\]' % wall, text):
        out[name] = [(float(a), float(b)) for a, b in re.findall(r'Vector2\(([-\d.]+), ([-\d.]+)\)', body)]
    return out


def perches(source, key, wall):
    """지도 자료에서 벽의 턱을 읽는다. [(id, u, y, 반폭, 뿌리의 길이)]"""
    text = (source / 'maps' / f'{key}_data.gd').read_text(encoding='utf-8')
    rows = re.findall(r'"id": "(%s_p\d+)", "kind": "(?:cone|fan)", "u": ([\d.]+), "y": ([\d.]+), "out": [\d.]+, "half": ([\d.]+), "root": ([\d.]+)' % wall, text)
    return [(r[0], *(float(v) for v in r[1:])) for r in rows]


def shots(folder):
    """표본마다 카메라의 자리와 각도. qa-eye/capture.py의 결과나 watch.py의 결과를 읽는다."""
    folder = Path(folder)
    if (folder / 'live.json').is_file():
        rows = json.loads((folder / 'live.json').read_text())
    else:
        rows = [json.loads(line) for line in (folder / '000-map/events.jsonl').read_text().splitlines()]
    return {r['data']['name']: r['data'] for r in rows if r['event'] == 'shot'}


def draw(spec, data, survey, source, runs, camera, png):
    from cut import AXIS, BLUE, GRID, INK, ORANGE, PAPER, SOFT, Pen, Water, legend, pieces, start_y, ticks
    from dry import records
    from water import Site
    tracks = {name: list(records(folder)) for name, folder in runs}
    site = Site(survey, spec['map'])
    water = Water(site)
    y0 = start_y(site)
    info = site.info['walls'][spec['wall']]
    wall = Wall(info['line'])
    wet = slick(source, spec['map'], spec['wall'])
    book = json.loads(data.read_text())
    px = spec['px']
    low, high = spec['range']
    tall = (high - low) * px
    gap, left, top = 66, 66, 128
    widths = [(spec['front'][1] - spec['front'][0]) * px] + [(c['span'][1] - c['span'][0]) * px for c in spec['cuts']]
    pen = Pen(left + sum(widths) + gap * len(widths), top + tall + 78)
    pen.text(28, 14, spec['title'], 18, INK, True)
    legend(pen, 28, 44, [('line', INK, '땅과 벽'), ('fill', (168, 203, 243), '젖은 면(손이 안 붙는다)'), ('thick', BLUE, '예상한 물의 자리'),
                         ('dash', BLUE, '물이 떨어지는 사이'), ('thick', ORANGE, '재생에서 몸이 지난 자리'), ('dash', INK, '실제 게임 카메라의 위아래 끝')])

    def frame(x, wide, name, note):
        pen.text(x, top - 46, name, 15, INK, True)
        pen.text(x, top - 25, note, 12, SOFT)
        for v in ticks(low, high, 9):
            pen.line([(x, top + (high - v) * px), (x + wide, top + (high - v) * px)], GRID, 1)
            pen.text(x - 8, top + (high - v) * px, f'+{v}' if v > 0 else str(v), 12, SOFT, False, 'rm')
        pen.line([(x, top + tall), (x + wide, top + tall)], AXIS, 1)

    def foot(x, wide, a, b, text):
        for v in ticks(a, b, 8):
            pen.text(x + (v - a) * px, top + tall + 6, f'{v:g}', 12, SOFT, False, 'ma')
        pen.text(x + wide / 2, top + tall + 26, text, 12, SOFT, False, 'ma')

    # 정면
    u0, u1 = spec['front']
    x = left
    frame(x, widths[0], '정면. 앞마당에서 북쪽을 본다', '왼쪽이 서쪽이다. 세로는 출발점 기준 고도(m)')

    def on(u, y):
        return x + (min(max(u, u0), u1) - u0) * px, top + (high - min(max(y - y0, low), high)) * px
    for name, poly in wet.items():
        pen.poly([on(*p) for p in poly], (168, 203, 243))
    ends = info['line']
    corners = [run[0] for run in wall.runs] + [wall.long]  # 발치와 꼭대기의 고도는 꺾임점마다 다르다
    for n in (3, 2):
        pen.line([on(u, p[n]) for u, p in zip(corners, ends)], INK, 2)
    for u, p in ((0, ends[0]), (wall.long, ends[-1])):
        pen.line([on(u, p[2]), on(u, p[3])], INK, 1.5)
    before = []  # 벽에서 front_at만큼 앞을 벽과 나란히 자른 수면
    for k in range(round((u1 - u0) / 0.25) + 1):
        spot = wall.at(u0 + k * 0.25, spec['front_at'])
        hit = water.at(*spot, site.height(*spot))
        before.append((u0 + k * 0.25, hit[0] if hit else None))
    for run in pieces(before, lambda r: r[1] is not None):
        if len(run) > 1:
            pen.line([on(*r) for r in run], BLUE, 4)
    for _, u, y, half, root in perches(source, spec['map'], spec['wall']):
        pen.poly([on(u - half, y), on(u + half, y), on(u, y - root)], (214, 214, 214), INK)
    for name, seen in tracks.items():
        run = []
        for f in seen:
            u, d = wall.of(f['pos'][0], f['pos'][2])
            if (f['state'] == 'climb' or f['floor'].startswith(spec['wall'])) and f['pos'][1] > ends[0][2] - 1 and -3 < d < 7:
                run.append(on(u, f['pos'][1]))
            else:
                if len(run) > 1:
                    pen.line(run, ORANGE, 2.5)
                run = []
        if len(run) > 1:
            pen.line(run, ORANGE, 2.5)
    for mark in spec['front_marks']:
        if 'box' in mark:
            (a, b), (c, d) = on(mark['box'][0], mark['box'][1]), on(mark['box'][2], mark['box'][3])
            pen.line([(a, b), (c, b), (c, d), (a, d), (a, b)], INK, 1.5, (5, 3))
        px_, py_ = on(*mark['at'])
        dx, dy = mark.get('shift', [0, 0])
        if mark.get('leader'):
            pen.line([(px_, py_), (px_ + dx, py_ + dy)], SOFT, 1)
        pen.text(px_ + dx, py_ + dy, mark['text'], 12, INK, mark.get('bold', False), mark.get('anchor', 'mm'), PAPER if mark.get('back', True) else None)
    foot(x, widths[0], u0, u1, '벽 선을 따라간 거리 u(m)')

    # 단면
    x += widths[0] + gap
    for cut, wide in zip(spec['cuts'], widths[1:]):
        d0, d1 = cut['span']
        frame(x, wide, f"{cut['id']}  {cut['name']}", cut['note'])

        def at(d, y, x=x):
            return x + (min(max(d, d0), d1) - d0) * px, top + (high - min(max(y - y0, low), high)) * px
        rows = [r for r in book[cut['id']] if d0 <= r[1] <= d1]
        ground = [r for r in rows if r[0] == 'ground']
        face = sorted((r for r in rows if r[0] == 'face'), key=lambda r: r[2])
        for run in [ground] if 'path' in cut else [[r for r in ground if r[2] < cut['foot'] + 20], [r for r in ground if r[2] >= cut['foot'] + 20]]:
            # 벽에서 끊긴 곳은 레이로 잰 벽면이 잇는다
            part = []
            for a in sorted(run, key=lambda r: r[1]):
                if part and (abs(a[2] - part[-1][2]) > 1.5 or a[1] - part[-1][1] > 0.5):
                    if len(part) > 1:
                        pen.line([at(r[1], r[2]) for r in part], INK, 2)
                    part = []
                part.append(a)
            if len(part) > 1:
                pen.line([at(r[1], r[2]) for r in part], INK, 2)
        pen.line([at(r[1], r[2]) for r in face], INK, 2)
        for run in pieces(face, lambda r: r[3].endswith('slick')):
            if len(run) > 1:
                pen.line([at(r[1] + 0.35, r[2]) for r in run], (168, 203, 243), 5)
                if 'path' in cut:
                    pen.line([at(r[1] + 0.35, r[2]) for r in run], BLUE, 3)
        if 'path' in cut:
            drops = pieces(face, lambda r: r[3].endswith('slick'))
            for a, b in zip(drops, drops[1:]):
                pen.line([at(a[-1][1] + 0.35, a[-1][2]), at(b[0][1] + 0.35, b[0][2])], BLUE, 2, (5, 4))
            wets = []
            for r in ground:
                hit = water.at(r[4], r[5], r[2])
                wets.append((r[1], hit[0] if hit else None))
            for run in pieces(wets, lambda r: r[1] is not None):
                if len(run) > 1:
                    pen.line([at(*r) for r in run], BLUE, 4)
            for a, b in cut.get('sheets', []):
                pen.line([at(*a), at(*b)], BLUE, 2, (5, 4))
        for name, seen in tracks.items():
            if name not in cut.get('runs', []):
                continue
            run = []
            for f in seen:
                u, d = wall.of(f['pos'][0], f['pos'][2])
                inside = d0 <= d <= d1 and abs(u - between(cut['way'], f['pos'][1])) < cut.get('beside', 6.0) and ends[0][2] - 4 < f['pos'][1]
                if inside:
                    run.append(at(d, f['pos'][1]))
                else:
                    if len(run) > 1:
                        pen.line(run, ORANGE, 2.5)
                    run = []
            if len(run) > 1:
                pen.line(run, ORANGE, 2.5)
        for look in cut.get('looks', []):
            shot = camera[look['shot']]
            cx, cy, cz = shot['camera']
            _, d = wall.of(cx, cz)
            half = shot['fov'] / 2
            for edge in (half, -half):
                tilt = math.radians(shot['pitch_deg'] + edge)
                reach = look.get('reach', 14.0)
                pen.line([at(d, cy), at(d - reach * math.cos(tilt), cy + reach * math.sin(tilt))], INK, 1, (4, 3))
            pen.dot(*at(d, cy), 3.5, INK)
            dx, dy = look.get('shift', [6, -8])
            pen.text(at(d, cy)[0] + dx, at(d, cy)[1] + dy, look['text'], 12, INK, False, look.get('anchor', 'lm'), PAPER)
        for mark in cut.get('marks', []):
            px_, py_ = at(*mark['at'])
            dx, dy = mark.get('shift', [0, 0])
            if mark.get('leader', True):
                pen.line([(px_, py_), (px_ + dx, py_ + dy)], SOFT, 1)
            pen.text(px_ + dx, py_ + dy, mark['text'], 12, INK, False, mark.get('anchor', 'lm'), PAPER)
        foot(x, wide, d0, d1, '벽 선에서 바깥(남쪽)으로 나온 거리(m)')
        x += wide + gap
    pen.save(png)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['measure', 'draw'])
    p.add_argument('--spec', type=Path, required=True)
    p.add_argument('--source', type=Path, default=Path('.'))
    p.add_argument('--out', type=Path)
    p.add_argument('--data', type=Path)
    p.add_argument('--survey', type=Path)
    p.add_argument('--run', action='append', default=[], metavar='이름=폴더')
    p.add_argument('--shots', type=Path, action='append', default=[])
    p.add_argument('--png', type=Path)
    a = p.parse_args()
    spec = json.loads(a.spec.read_text())
    if a.what == 'measure':
        text = (a.source / 'maps' / f"{spec['map']}_data.gd").read_text(encoding='utf-8')
        row = re.search(r'\{"id": "%s".*?"line": (\[\[.*?\]\])' % spec['wall'], text, re.S)
        measure(spec, a.source.resolve(), json.loads(row[1]), a.out)
        return
    camera = {}
    for folder in a.shots:
        camera.update(shots(folder))
    draw(spec, a.data, a.survey, a.source, [r.split('=', 1) for r in a.run], camera, a.png)


if __name__ == '__main__':
    main()
