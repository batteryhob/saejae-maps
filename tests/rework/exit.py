"""B 속마당에서 서편 길(b_f4)이 어디까지 보이는지 잰다.

마당을 벗어나 건널섬으로 내려가는 구간의 가운데 선을 1 m 간격으로 나눈다. 자리마다 게임 카메라의 화면에 들고 지형에 가리지 않는 점이
가장자리부터 몇 m나 이어지는지 센다. 검수 자리는 tests/reaudit/cameras의 b-exit-check가 선 곳이고 방위도 같다. 화면은 만들지 않는다.

python3 -B tests/rework/exit.py --source 기준사본 후보사본 --survey 전 후 --work DIR --out docs/rework/exit.json
--survey는 quick.py의 --out이다.
"""
import argparse
import json
import os
from pathlib import Path
import sys

from view import shoot

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / '.agents/skills/saejae-level-review/scripts'))
import stage  # noqa: E402

EDGE, FOOT = -6.5, -54.0  # 마당의 서쪽 가장자리와 건널섬에 닿는 자리의 x
# (이름, x, z, 방위, 부앙)
STATIONS = [('벼랑턱 서쪽', -34, -209.6, -90, -8), ('벼랑턱 가운데', -22, -211, -72, -8), ('벼랑턱 끝', -10, -217, -50, -8),
            ('검수 b-exit-check', 2.64, -232.96, 75.9, 0), ('마당 한가운데', 2, -238, 85, -8), ('산삼 앞에서 돌아섬', 4, -249, 180, -8),
            ('산삼 앞에서 서편으로 더 돌림', 4, -249, 140, -8), ('서편 어귀', -4, -236, 100, -8)]


def stamp(source):
    here = Path.cwd()
    os.chdir(source)
    try:
        return stage.fingerprint(stage.files(stage.RUNTIME))
    finally:
        os.chdir(here)


def seen(source, survey, out):
    trace = json.loads((survey / 'b.json').read_text())['floors']['b_f4']['trace']
    goals = [{'xyz': [q[0], q[1] + 0.1, q[2]]} for q in reversed(trace) if FOOT <= q[0] <= EDGE]
    rows = [dict(id=f'{k}', x=x, z=z, yaw_deg=yaw, pitch_deg=pitch, targets=goals) for k, (_, x, z, yaw, pitch) in enumerate(STATIONS)]
    runs = []
    for found in shoot(source, 'b', rows, out):
        run = 0
        for k, t in enumerate(found['targets']):
            if t['in_frame'] and not t['clear']:
                break
            run = k + 1 if t['in_frame'] else run  # 발밑이라 화면 아래로 빠진 점은 끊긴 것으로 보지 않는다
        runs.append(run)
    return len(goals), runs


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for name in ('--source', '--survey'):
        p.add_argument(name, type=Path, nargs=2, required=True, metavar=('전', '후'))
    p.add_argument('--work', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    (_, was), (long, now) = [seen(s.resolve(), q, (a.work / str(n)).resolve()) for n, (s, q) in enumerate(zip(a.source, a.survey))]
    rows = [dict(station=name, at=[x, z], yaw_deg=yaw, pitch_deg=pitch, unbroken_m=[m, n]) for (name, x, z, yaw, pitch), m, n in zip(STATIONS, was, now)]
    for r in rows:
        print(f"{r['station']}: {r['unbroken_m'][0]} → {r['unbroken_m'][1]} m")
    a.out.write_text(json.dumps(dict(baseline=stamp(a.source[0]), candidate=stamp(a.source[1]), floor='b_f4', road_m=long, stations=rows), ensure_ascii=False, indent=1)
                     + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
