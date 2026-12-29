"""Read-only regression check for the six reviewed woodland plans. No planner imports."""
from pathlib import Path
import csv
import hashlib
import json
import os
import re
import sys

os.environ["OPENBLAS_NUM_THREADS"] = os.environ["OMP_NUM_THREADS"] = "1"
import numpy as np
from scipy.spatial import cKDTree

# Minimum row reduction in percent, selected adults, input fingerprint and release plan digest.
# The percentage floors retain 90% of the reviewed relative reduction, rounded down.
# Input fingerprints cover the pose CSV and uncompressed numeric grids, not zip metadata.
REFERENCE = {
    'a': (52, 196, '9b4015ea63eed934ad977d9081da7a1d0138c83cc7334ba0c62027a9d277bc79',
          '2d758dafff45158b7206e491865354c5a6a9e7a639cdb76620bff2e446d35386'),
    'b': (51, 159, 'b8b4f9200ef6ec8f9ecd6dfc884f748b45b62fc83eb4ea2166666436d63df459',
          'ffbead6eeb17d58ac7463112c9f931dc9a49d98f086b00cbed1356fbbf663617'),
    'c': (41, 500, '8a1d9b23cc94a3b77c7f341c9d0977306e1251df2ce17f3c5bae90a8f24b7c38',
          'ae3c10b32477ce9be29239d5bc6e0b2c6c84ed294f0ccc566ae4e93b607da3e0'),
    'd': (13, 563, '185f78196d540c75b8bff462419f631f21927eb160c78c517701d194e095cefc',
          '72fcb89014d6b2551d04e21739fb367d2508c6c3a067ae908263700c7fc7359e'),
    'e': (36, 358, 'd42ed126829a02d0dbc12f7a025805472a35678ac0e6b8cbf6205ce05454abbf',
          'ec9389724b3762c687cb1d8fab8369bcb4d4a7051b40db1e99e93bc54c322ddb'),
    'f': (28, 414, '34c082ea95c4472a3c5726a254a5adc1d479778025d57b2d87172b510ee33a96',
          '1462780aecaefd5d4be4e1159904f13aff5a9fd3d97c7d4478e9334019af155e'),
}


class ChangedBaseline(Exception):
    pass


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def neighbourhood(points):
    tree = cKDTree(points)
    d, ix = tree.query(points, 7)
    d, ix = d[:, 1:], ix[:, 1:]
    require(np.all(d[:, 0] > 0), 'duplicate root coordinates')
    arms = (points[ix] - points[:, None]) / d[:, :, None]
    pair = arms @ arms.transpose(0, 2, 1)
    ratio = d[:, :, None] / d[:, None, :]
    short = d < 10
    line = ((pair < -.955) & (ratio > .69) & (ratio < 1.45)
            & short[:, :, None] & short[:, None, :]).any(axis=(1, 2))
    return tree, d, line


def measure(points, grid):
    tree, d, line = neighbourhood(points)
    nearest = d[:, 0].clip(0, 12)
    return dict(adults=len(points), rows=int(line.sum()), groups=int((d[:, 1] <= 5).sum()),
                open_6m=int((tree.query(grid)[0] > 6).sum()), plantable=len(grid),
                neighbour_median=round(float(np.median(d[:, 0])), 3),
                neighbour_cv=round(float(nearest.std() / nearest.mean()), 3))


def seeds(m, points, sizes, eligible):
    """Independently replay only the first-pass seed draw, before any candidate selection."""
    tree, d, line = neighbourhood(points)
    rng = np.random.default_rng(50109 + ord(m))
    radius = rng.uniform(8.5, 16.5, len(points)) * (.76 if m == 'd' else 1.)
    priority = rng.uniform(0., .72, len(points)) + sizes[:, 1] / 10 - .45 * line + .14 * (d[:, 1] < 5)
    available = eligible.copy()
    anchors = set()
    for i in np.argsort(-priority):
        if available[i]:
            anchors.add(int(i))
            available[tree.query_ball_point(points[i], radius[i])] = False
    return anchors


def approved(base, m, source, second=False):
    """Reconstruct XYZ and ordered source IDs from land approvals and C++ heights."""
    folder = base / ('crowded' if second else 'candidates')
    mask = folder if second else base / 'land'
    ids = set(map(int, (mask / f'{m}.allow').read_text().split()))
    fits = {int(i): float(y) for i, y in (r.split() for r in (folder / f'{m}.fit').read_text().splitlines())}
    ranks = np.loadtxt(folder / f'{m}.rank', ndmin=2)
    choices = read(folder / ('selected' if second else f'{m}.selected'))
    order = list(map(int, choices))
    if not second:
        order.sort()
    result = []
    for i in order:
        uid = choices[str(i)]
        require(0 <= i < len(source) and uid in ids and uid in fits, f'unapproved site {uid}')
        tag, original, _, x, z = ranks[uid]
        require(tag == uid and original == i, f'candidate {uid} does not match root {i}')
        result.append([*source[i], x, fits[uid], z])
    return order, result


def check(base, m, dimensions, summary):
    threshold, count, terrain_hash, plan_hash = REFERENCE[m]
    path = base / 'fit' / f'{m}.csv'
    fingerprint = hashlib.sha256(path.read_bytes().replace(b'\r\n', b'\n'))
    with np.load(base / 'land' / f'{m}.npz', allow_pickle=False) as land:
        for field in ('origin', 'step', 'safe', 'loose', 'y', 'slope', 'edge'):
            fingerprint.update(land[field].tobytes())
        if fingerprint.hexdigest() != terrain_hash:
            raise ChangedBaseline('terrain grid or source poses changed, review a new baseline')
        grid = np.argwhere(land['safe'] | land['loose'])[:, ::-1] * land['step'] + land['origin']
    with path.open(newline='') as stream:
        rows = list(csv.DictReader(stream))

    def cols(*names):
        return np.array([[r[k] for k in names] for r in rows], dtype=float)

    old = cols('orig_x', 'orig_z').astype(np.float32).astype(float)
    source = cols('src_x', 'src_z')
    adults = ~cols('young', 'locked', 'ledge').any(axis=1)
    models = [r['key'].split('_')[0] + r['key'][-1] for r in rows]
    sizes = np.array([dimensions.get(k, (3, 10)) for k in models]) * cols('width', 'height')
    eligible = adults & (cols('lods')[:, 0] == 3) & (sizes[:, 0] < 6) & (sizes[:, 1] > 3.6)
    eligible &= (source.astype(np.float32) == old).all(axis=1)
    eligible &= np.array([not k.startswith('willow') for k in models])
    anchors = seeds(m, old, sizes, eligible)
    first, rebuilt = approved(base, m, source)
    require(not anchors.intersection(first), 'first-pass canopy seed moved')
    second = []
    if m == 'd':
        require(rebuilt == read(base / 'crowded/first.json'), 'D first-pass plan mismatch')
        second, extra = approved(base, m, source, second=True)
        rebuilt.extend(extra)
    indices = first + second
    require(len(indices) == len(set(indices)) == count, 'duplicate or missing source')
    require(eligible[indices].all(), 'protected or ineligible root moved')
    path = base / 'game/art/shared/groves' / f'{m}.json'
    entries = read(path)
    require(entries == rebuilt, 'final plan differs from approved source and destination rows')
    xyz = np.asarray(entries, dtype=float)[:, 2:].astype(np.float32)
    require(np.isfinite(xyz).all(), 'invalid destination')
    new = old.copy()
    new[indices] = xyz[:, [0, 2]]
    moved = np.linalg.norm(new - old, axis=1)
    require(np.count_nonzero(moved) == count, 'zero-distance move')
    require(len(np.unique(new, axis=0)) == len(old), 'duplicate final positions')

    before = measure(old[adults], grid)
    after = measure(new[adults], grid)
    delta = before['rows'] - after['rows']
    require(100 * delta >= threshold * before['rows'], f'row reduction below {threshold}%')
    require(after['groups'] > before['groups'], 'cluster membership did not increase')
    require(after['open_6m'] > before['open_6m'], 'open area did not increase')
    report = read(base / 'candidates' / f'{m}.metrics')
    require(report['before'] == before and report['after'] == after, 'incorrect recorded layout metrics')
    require(report['m'] == m and report['moved'] == count and
            report['median'] == round(float(np.median(moved[indices])), 2), 'incorrect move statistics')

    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    require(digest == plan_hash, 'reviewed JSON digest differs')
    if summary:
        record = summary['maps'][m]
        totals = record['counts']
        require(record['groves_sha256'] == digest and totals['moved'] == count and
                totals['roots'] == len(rows) and totals['adults'] == before['adults'] and
                totals['tree_issues'] == totals['stone_issues'] == 0, 'clearance summary mismatch')
    release = base / 'release/art/shared/groves' / path.name
    if release.exists():
        require(path.read_bytes() == release.read_bytes(), 'release differs from generated plan')
    print(f"PASS {m}  moved {count}  rows {before['rows']} -> {after['rows']} "
          f"(-{100*delta/before['rows']:.1f}%, minimum {threshold}%)  "
          f"clusters {before['groups']} -> {after['groups']}  "
          f"open {before['open_6m']} -> {after['open_6m']}  "
          f"seeds {len(anchors)} (second-pass moves {len(anchors.intersection(second))})", flush=True)


def main(base):
    dimensions = {}
    for line in (base / 'dims.log').read_text().splitlines():
        if re.match(r'^\w+\d \[', line):
            dimensions[line.split()[0]] = np.array(re.findall(r'\d+\.\d+', line), float).reshape(-1, 2).max(0)
    require(dimensions, 'missing mesh dimensions')
    summary = next((read(base / f) for f in ('final/summary.json', 'fit/final/summary.json')
                    if (base / f).is_file()), None)
    if summary is None:
        require((base / 'final/SUCCESS').read_text().strip() == 'replay', 'missing generation summary')
    failed = changed = False
    for m in REFERENCE:
        try:
            check(base, m, dimensions, summary)
        except ChangedBaseline as exc:
            print('REVIEW', m, exc)
            changed = True
        except (ValueError, KeyError, TypeError, IndexError, OSError) as exc:
            print('FAIL', m, exc)
            failed = True
    return 1 if failed else 2 if changed else 0


if __name__ == '__main__':
    if len(sys.argv) != 2:
        print('Usage: python3 tools/art_check.py RUN_DIRECTORY')
        sys.exit(1)
    try:
        sys.exit(main(Path(sys.argv[1])))
    except (ValueError, OSError) as error:
        print('FAIL', error)
        sys.exit(1)
