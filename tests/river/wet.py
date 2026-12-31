"""같은 자리의 게임 카메라에 예상 수면을 덧그려 찍는다. 물길로 적은 바닥만큼 물이 찬다고 보고, 전후를 같은 규칙으로 그린다.

젖은 땅은 dry.py가 센 그대로다. 골바닥에서 --depth만큼 차고 하류로 갈수록 높아지지 않으며, 거기서 이어진 낮은 자리는
길로 넘친 곳까지 모두 칠한다. --path로 적은 바닥에는 가운데 선을 주황 띠로 얹는다. 물벼랑의 젖은 면은 물길로 적은 바닥이 아니라 그리지 않는다.
게임과 맵은 바꾸지 않는다. 그림의 물과 띠는 검수용이고 아트가 아니다.

python3 -B tests/river/run.py tests/river/wet.py --map d --source GAME --survey SURVEY [--source ...] --cases VIEWS --out OUT --path d_f1 d_f5
python3 -B tests/ridge/run.py tests/river/wet.py --map a --source GAME --survey SURVEY --cases tests/ridge/views/a.json --out OUT --path a_f1 a_f3
"""
import argparse
import json
import os
from pathlib import Path
import sys

import numpy as np
from scipy.ndimage import distance_transform_edt

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
sys.path.insert(0, str(HERE))
import view  # noqa: E402
from dry import Land  # noqa: E402
from water import DEPTH, Site  # noqa: E402

BLUE, ORANGE = [0.15, 0.49, 0.88, 0.8], [0.96, 0.45, 0.19, 0.9]
MORE = 0.8  # 젖은 칸을 물가 안쪽으로 묻는 폭. 지면이 가려 물가가 된다


def strip(rows):
    """[(왼쪽 점, 오른쪽 점)]을 삼각형으로 잇는다."""
    out = []
    for (a, b), (c, d) in zip(rows, rows[1:]):
        out += [a, b, c, b, d, c]
    return out


def water(land):
    """젖은 칸의 수면을 판으로 잇는다. 넓힌 칸의 수면은 가장 가까운 젖은 칸과 같다."""
    if not land.wet.any():
        return []
    far, at = distance_transform_edt(~land.wet, return_indices=True)
    wide = far * land.step <= MORE
    level = np.where(wide, land.up[at[0], at[1]], 0.0)
    total, count = np.zeros((level.shape[0] + 1, level.shape[1] + 1)), np.zeros((level.shape[0] + 1, level.shape[1] + 1))
    for k in (0, 1):
        for i in (0, 1):
            total[k:k + level.shape[0], i:i + level.shape[1]] += level
            count[k:k + level.shape[0], i:i + level.shape[1]] += wide
    corner = total / np.maximum(count, 1)
    out = []
    for k, i in zip(*np.nonzero(wide)):
        x, z = land.x0 + i * land.step, land.z0 + k * land.step
        a, b = [x, float(corner[k, i]), z], [x + land.step, float(corner[k, i + 1]), z]
        c, d = [x, float(corner[k + 1, i]), z + land.step], [x + land.step, float(corner[k + 1, i + 1]), z + land.step]
        out += [a, b, c, b, d, c]
    return [[round(v, 3) for v in p] for p in out]


def path(site, key, wide=0.35):
    rows = []
    for s in site.stations(key):
        y = site.height(s[1], s[3]) + 0.06
        rows.append(([s[1] + s[4] * wide, y, s[3] + s[5] * wide], [s[1] - s[4] * wide, y, s[3] - s[5] * wide]))
    return strip(rows)


def sheets(site, depth, paths):
    out = [dict(color=BLUE, points=water(Land(site, depth, 0.5)))]
    return [r for r in out + [dict(color=ORANGE, points=path(site, key)) for key in paths if key in site.floors] if r['points']]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--map', required=True)
    p.add_argument('--source', type=Path, action='append', required=True)
    p.add_argument('--survey', type=Path, action='append', required=True, help='같은 차례의 quick.py 결과')
    p.add_argument('--name', action='append', default=[], help='같은 차례의 이름')
    p.add_argument('--cases', type=Path, action='append', required=True)
    p.add_argument('--only', nargs='+', default=[])
    p.add_argument('--path', nargs='+', default=[])
    p.add_argument('--depth', type=float, default=DEPTH)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--sheet', default='sheet')
    a = p.parse_args()
    cases = [r for f in a.cases for r in json.loads(f.read_text()) if not a.only or r['id'] in a.only]
    view.VIEWS = HERE / 'wet.gd'
    out, found = a.out.resolve(), []
    out.mkdir(parents=True, exist_ok=True)
    with view.Screen() as display:
        for k, (source, survey) in enumerate(zip(a.source, a.survey)):
            name = a.name[k] if k < len(a.name) else str(k)
            listing = out / f'{name}-water.json'
            listing.write_text(json.dumps(sheets(Site(survey, a.map), a.depth, a.path)))
            os.environ['WATER'] = str(listing)
            found.append((name, view.shoot(source.resolve(), a.map, cases, out / name, display)))
    rows = []
    for n, case in enumerate(cases):
        for name, result in found:
            r = result[n]
            rows.append((f"{name}  {case['id']}  발 {r['player'][0]:.1f},{r['player'][1]:.1f},{r['player'][2]:.1f}  "
                         f"yaw {r['yaw_deg']:.0f} pitch {r['pitch_deg']:.0f}", out / name / f"{case['id']}.png"))
    view.sheet(rows, out / f'{a.sheet}.png')
    print(out / f'{a.sheet}.png')


if __name__ == '__main__':
    main()
