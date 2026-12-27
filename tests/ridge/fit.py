"""판(pad)의 고도와 기울기를 이웃한 길·물길에 맞춘다. 재는 식은 schema.gd의 _check_spacing()과 같다.

가장자리의 표본이 이웃 안에 들고 고도차가 0.5 m 이하면 이은 자리, 0.5 m를 넘고 3 m보다 가까우면 어긋난 자리다.
어긋난 자리에서 15 m 안에 이은 자리가 있어야 한다. 맵은 고치지 않는다.

../river/tests/river/fit.py에서 가져왔다. 재는 법은 그대로다.

python3 -B tests/ridge/run.py tests/ridge/fit.py --out SURVEY --map a --pad a_p2 --with a_f1 a_f3 a_f28 [--y -4 --tilt 0 0] [--search]
"""
import argparse
import itertools
import math
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from water import Site, away  # noqa: E402


def probe(site, key, x, z, pads):
    """(가장자리까지, 적은 고도). schema.gd의 _probe()."""
    f = site.floors[key]
    if key in pads:
        y, tx, tz, mx, mz = pads[key]
        return site.edge(key, x, z), y + tx * (x - mx) + tz * (z - mz)
    best = (math.inf, 0.0)
    for a, b in zip(f['rows'], f['rows'][1:]):
        far, t, side = away(x, z, a[0], a[2], b[0], b[2])
        n = 4 if side > 0 else 5
        e = far - (a[n] + (b[n] - a[n]) * t)
        if e < best[0]:
            best = (e, a[1] + (b[1] - a[1]) * t)
    return best


def rims(site, key, pads):
    f, out = site.floors[key], []
    if key in pads:
        y, tx, tz, mx, mz = pads[key]
        for a, b in zip([f['poly'][-1], *f['poly']], f['poly']):
            n = math.ceil(math.dist(a[:2], b[:2]) / 2.5)
            for k in range(n):
                x, z = a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n
                out.append((x, y + tx * (x - mx) + tz * (z - mz), z))
        return out
    rows = f['rows']
    for n, r in enumerate(rows):
        a, b = rows[max(n - 1, 0)], rows[min(n + 1, len(rows) - 1)]
        long = math.hypot(b[0] - a[0], b[2] - a[2])
        left = ((b[2] - a[2]) / long, (a[0] - b[0]) / long)
        out += [(r[0] + left[0] * r[4], r[1], r[2] + left[1] * r[4]), (r[0] - left[0] * r[5], r[1], r[2] - left[1] * r[5])]
    return out


def judge(site, one, two, pads):
    """one의 가장자리를 two에 대어 [(이은 자리)], [(어긋난 자리, 15 m 안의 이음에서 모자란 거리)]"""
    joints, clashes = [], []
    for x, y, z in rims(site, one, pads):
        e, level = probe(site, two, x, z, pads)
        step = abs(level - y)
        if e >= 3.0 - 1e-3:
            continue
        if step > 0.5 + 1e-3:
            clashes.append((x, z, step, max(e, 0.0)))
        elif e <= 0:
            joints.append((x, z, step))
    bad = []
    for x, z, step, e in clashes:
        near = min((math.hypot(x - j[0], z - j[1]) for j in joints), default=math.inf)
        if near > 15.0:
            bad.append((x, z, step, e, near))
    return joints, clashes, bad


def mid(f):
    return tuple(sum(p[k] for p in f['poly']) / len(f['poly']) for k in (0, 1))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--source', type=Path, default=Path(__file__).resolve().parents[2], help='맵 데이터를 읽을 사본')
    p.add_argument('--pad')
    p.add_argument('--with', dest='near', nargs='+', required=True)
    p.add_argument('--y', type=float)
    p.add_argument('--tilt', type=float, nargs=2)
    p.add_argument('--search', action='store_true', help='고도와 기울기를 훑어 가장 큰 고도차와 어긋난 자리가 적은 값을 찾는다')
    a = p.parse_args()
    site = Site(a.out, a.map)
    text, pads = (a.source / 'maps' / f'{a.map}_data.gd').read_text(), {}
    for key, f in site.floors.items():
        if f['kind'] == 'pad':  # 결과 파일에는 기울기가 없어 맵 데이터에서 읽는다
            row = re.search(r'"id": "%s".*?"y": ([-\d.]+), "tilt": Vector2\(([-\d.]+), ([-\d.]+)\)' % key, text)
            pads[key] = (*(float(v) for v in row.groups()), *mid(f))
    if a.pad and a.y is not None:
        pads[a.pad] = (a.y, *(a.tilt or pads[a.pad][1:3]), *pads[a.pad][3:])
    keys = [a.pad] if a.pad else []
    pairs = [(x, y) for x, y in itertools.permutations(keys + a.near, 2) if not a.pad or a.pad in (x, y)]
    if a.search:
        y0, tx0, tz0 = pads[a.pad][:3]
        found = []
        for dy, dx, dz in itertools.product([k * 0.08 for k in range(-5, 6)], [k * 0.02 for k in range(-5, 6)], [k * 0.02 for k in range(-6, 7)]):
            trial = {**pads, a.pad: (y0 + dy, tx0 + dx, tz0 + dz, *pads[a.pad][3:])}
            bad, worst = 0, 0.0
            for one, two in pairs:
                joints, clashes, out = judge(site, one, two, trial)
                bad += len(out)
                worst += sum(max(0.0, c[2] - 0.5) for c in clashes if c[3] == 0)
            found.append((bad, round(worst, 2), round(y0 + dy, 2), round(tx0 + dx, 4), round(tz0 + dz, 4)))
        for row in sorted(found)[:12]:
            print('  어긋남 %d, 넘친 고도차 합 %.2f m: y %.2f, tilt (%.4f, %.4f), 기울기 %.1f도' % (
                *row, math.degrees(math.atan(math.hypot(row[3], row[4])))))
        return
    for one, two in pairs:
        joints, clashes, bad = judge(site, one, two, pads)
        print(f'{one} -> {two}: 이은 자리 {len(joints)}, 고도차 0.5 m를 넘는 가까운 자리 {len(clashes)}, 이음에서 먼 것 {len(bad)}')
        for x, z, step, e, near in bad[:6]:
            print(f'    x {x:.1f}, z {z:.1f} 고도차 {step:.2f} m, 떨어진 거리 {e:.1f} m, 가장 가까운 이음 {near:.1f} m')


if __name__ == '__main__':
    main()
