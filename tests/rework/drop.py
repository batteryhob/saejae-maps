"""뛰어내리는 턱에 서기 전부터 아래 길이 화면에 드는지 잰다.

자리마다 게임 카메라를 진행 방향으로 두고, 아래 길의 가운데 선에서 수평으로 --reach 안에 있는 1 m 간격 점이 화면 안에 들고
지형에 가리지 않는지 센다. 같은 자리에서 시점을 아래 길 쪽으로 돌린 경우도 함께 잰다. 화면은 만들지 않는다.
"""
import argparse
import json
from math import atan2, degrees, hypot
from pathlib import Path

from view import shoot

# 전은 골이 (-68.5, 11)에서 끝난다. 후는 (-71.2, 14.4)에서 바위턱으로 이어진다
STATIONS = {
    'before': [('쉼터 앞', -97, 8, -112), ('끝 13 m 앞', -82, 14, -80), ('끝 5 m 앞', -73.3, 12, -77), ('마지막 땅', -68.5, 11, -77)],
    'after': [('쉼터 앞', -97, 7, -85), ('끝 20 m 앞', -86, 5.6, -100), ('끝 10 m 앞', -79, 7, -120), ('골 끝', -73.3, 11.2, -140),
              ('바위턱 6 m', -68.6, 18.4, -153), ('바위턱 14 m', -65.1, 25.2, -145),
              ('바위턱 21 m', -60.7, 31.3, -135), ('바위턱 끝', -51.4, 38.8, -125)]}


def cases(survey, stations, path_id, reach):
    trace = json.loads((survey / 'f.json').read_text())['floors'][path_id]['trace']
    rows = []
    for n, (name, x, z, yaw) in enumerate(stations):
        near = [p for p in trace if hypot(p[0] - x, p[2] - z) <= reach]
        goal = min(trace, key=lambda p: hypot(p[0] - x, p[2] - z))
        turn = degrees(atan2(-(goal[0] - x), -(goal[2] - z)))
        for tag, look, pitch in (('진행 -8', yaw, -8.0), ('아래로 -8', turn, -8.0), ('아래로 -32', turn, -32.16)):
            rows.append(dict(id=f'{n}{tag}', x=x, z=z, yaw_deg=look, pitch_deg=pitch,
                             targets=[{'xyz': [p[0], p[1] + 0.1, p[2]]} for p in near]))
            rows[-1]['label'] = (name, tag, len(near))
    return rows


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, nargs=2, required=True, help='전 후')
    p.add_argument('--survey', type=Path, nargs=2, required=True, help='전 후 quick.py --out')
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--reach', type=float, default=16)
    args = p.parse_args()
    report = {}
    for kind, source, survey in zip(('before', 'after'), args.source, args.survey):
        rows = cases(survey, STATIONS[kind], 'f_f1', args.reach)
        found = shoot(source.resolve(), 'f', [{k: v for k, v in r.items() if k != 'label'} for r in rows], (args.out / kind).resolve())
        report[kind] = []
        for row, r in zip(rows, found):
            name, tag, count = row['label']
            seen = [t for t in r['targets'] if t['in_frame'] and t['clear']]
            line = dict(station=name, look=tag, at=[round(v, 2) for v in r['player']], points=count, seen=len(seen),
                        nearest=round(min((t['distance_m'] for t in seen), default=0), 1))
            report[kind].append(line)
            print(kind, name, tag, f"발 {line['at']}", f'{len(seen)}/{count}', f"가장 가까운 {line['nearest']} m")
    (args.out / 'drop.json').write_text(json.dumps(report, ensure_ascii=False, indent=1))


if __name__ == '__main__':
    main()
