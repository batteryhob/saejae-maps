"""이전 자리에서 다시 읽은 물가, 합류, 수원, 아트팀 흙길. JSON을 표준 출력으로 보낸다."""
import csv
import hashlib
import json
import math
from collections import Counter

from water import ROOT, ask


def main():
    trials = ROOT / 'docs/hydro/trials'
    rim = json.loads((trials / '6b/rim-76e1e4de.json').read_text())['sites']
    with (trials / 'sections-results.csv').open(newline='') as source:
        original = list(csv.DictReader(source))
    route = [(float(r['trail_x']), float(r['trail_z'])) for r in original]
    former = [(float(r['old_paint_x']), float(r['old_paint_z'])) for r in original]
    banks = [row['xz'] for row in rim]
    west = [(-13.1 + i * .01, 148.2) for i in range(31)]
    # 10 cm 격자에서 고립된 수원 1칸에서 수원 첫 단면의 하상 저점까지 1 mm 이하로 나눈다.
    start = (-83.8, -179.6)
    book, state = ask({})
    x, _, z = book['sections']['d_s4'][0]['bed']
    n = math.ceil(math.dist(start, (x, z)) * 1000)
    head = [(start[0] + (x - start[0]) * i / n, start[1] + (z - start[1]) * i / n) for i in range(n + 1)]
    points = banks + route + former + west + head
    raw = ask(dict(points=points))
    assert state['same'] and raw[-1]['same'] and raw[0] == book and len(raw) == len(points) + 2
    data = iter(raw[1:-1])

    def sample(points):
        return [dict(xz=p, **{k: row.get(k) for k in ('wet', 'reach', 'kind', 'surface', 'depth', 'ground')})
                for p, row in zip(points, data)]

    fixed, path, paint, west_points, link = map(sample, (banks, route, former, west, head))
    wet = lambda rows: sum(bool(r['wet']) for r in rows)
    out = {'water_sha256': hashlib.sha256((ROOT / 'src/geo/water.gd').read_bytes()).hexdigest(),
           'same': True, 'old_banks': {'n': len(fixed), 'wet_now': wet(fixed), 'rows': fixed},
           'legacy': {'n': len(path), 'path_wet': wet(path), 'paint_wet': wet(paint),
                      'path_kinds': Counter(r['kind'] for r in path if r['wet']),
                      'path_stations': [i for i, r in enumerate(path) if r['wet']],
                      'max_depth': max((r['depth'] for r in path if r['wet']), default=0.0)},
           'west': {'n': len(west), 'wet': wet(west_points), 'rows': west_points},
           'source': {'n': len(head), 'wet': wet(link), 'from': start, 'to': [x, z],
                      'min_depth_m': min(r['depth'] for r in link)}}
    print(json.dumps(out, indent=2, allow_nan=False))


if __name__ == '__main__':
    main()
