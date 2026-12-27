"""벽면이 판 사이에 얼마나 달라졌는지 잰다. 벽 앞 14 m에서 벽으로 레이를 쏘아 맞은 자리를 견준다(falls.py, rays.gd).

벽의 굴곡은 발치와 꼭대기의 높이에서 다시 만들어지므로, 발치 한 점만 고쳐도 벽 전체의 잔 굴곡이 달라질 수 있다.
턱마다 둘레 3 m를 따로 적는다. 숫자가 작아도 등반은 패드로 다시 확인한다.

python3 -B tests/river/run.py tests/river/face.py --map d --wall d_w1 --source A --source B [--step 1] --json OUT
"""
import argparse
import json
from pathlib import Path
import re

import numpy as np

from falls import Wall, perches, shoot


def rows(source, key, wall):
    text = (source / 'maps' / f'{key}_data.gd').read_text(encoding='utf-8')
    return json.loads(re.search(r'\{"id": "%s".*?"line": (\[\[.*?\]\])' % wall, text, re.S)[1])


def scan(source, key, line, us, ys):
    wall, rays = Wall(line), []
    for y in ys:
        for u in us:
            a, b = wall.at(u, 14.0), wall.at(u, -9.0)
            rays.append([a[0], float(y), a[1], b[0], float(y), b[1]])
    hits = shoot(source, key, rays)
    deep = [wall.of(h[0], h[2])[1] if h else np.nan for h in hits]
    kind = [h[4] if h else '' for h in hits]
    return np.array(deep).reshape(len(ys), len(us)), np.array(kind).reshape(len(ys), len(us))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--map', required=True)
    p.add_argument('--wall', required=True)
    p.add_argument('--source', type=Path, action='append', required=True)
    p.add_argument('--step', type=float, default=1.0)
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    lines = [rows(s, a.map, a.wall) for s in a.source]
    long, top = Wall(lines[0]).long, lines[0][0][3]
    low = max(r[2] for line in lines for r in line) + 0.5
    us, ys = np.arange(0.5, long, a.step), np.arange(low, top - 0.5, a.step)
    faces = [scan(s.resolve(), a.map, line, us, ys) for s, line in zip(a.source, lines)]
    (d0, k0), out = faces[0], []
    for source, (d1, k1) in zip(a.source[1:], faces[1:]):
        gap = np.abs(d1 - d0)
        row = dict(before=str(a.source[0]), after=str(source), points=int(gap.size), median=round(float(np.nanmedian(gap)), 3), p95=round(float(np.nanpercentile(gap, 95)), 3),
                   most=round(float(np.nanmax(gap)), 3), slick_changed=int((k0 != k1).sum()), ledges={})
        for name, u, y, half, root in perches(a.source[0], a.map, a.wall):
            near = (np.abs(us[None, :] - u) <= half + 3) & (ys[:, None] <= y + 3) & (ys[:, None] >= y - root - 3)
            row['ledges'][name] = [round(float(np.nanmedian(gap[near])), 3), round(float(np.nanmax(gap[near])), 3)]
        row['over_half'] = int((gap > 0.5).sum())
        row['worst'] = [[round(float(us[i]), 1), round(float(ys[k]), 1), round(float(gap[k, i]), 2), k0[k, i], k1[k, i]]
                        for k, i in sorted(np.argwhere(gap > 0.5).tolist(), key=lambda c: -gap[c[0], c[1]])[:12]]
        out.append(row)
        print(f"{source}: {row['points']}점, 차이 가운데값 {row['median']} m, 95% {row['p95']} m, 0.5 m 넘는 점 {row['over_half']}, 최대 {row['most']} m, 면의 종류가 바뀐 점 {row['slick_changed']}")
        print('   크게 다른 자리 (u, y, 차이)', [r[:3] for r in row['worst']])
        for name, (mid, most) in row['ledges'].items():
            print(f'   {name:9} 둘레 가운데값 {mid} m, 최대 {most} m')
    if a.json:
        a.json.write_text(json.dumps(out, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
