"""관문까지 가는 입력의 맵별 거리와 시간을 기준판의 기록과 맞댄다. tests/reaudit/{first,second}/check.py가 찍은 JSON만 읽는다.

python3 -B tests/rework/gates.py --logs OUT/gate-abc.log OUT/gate-def.log --out docs/rework/gates.json
"""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def printed(path):
    """진행 줄 뒤에 붙은 JSON 하나를 읽는다."""
    text = path.read_text(encoding='utf-8')
    return json.loads(text[text.index('\n{\n') + 1 if not text.startswith('{') else 0:])


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--logs', type=Path, nargs=2, required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    out, worst = {}, (0.0, 0.0)
    for name, log in zip(('first', 'second'), a.logs):
        was = json.loads((ROOT / f'docs/reaudit/{name}.json').read_text())
        now = printed(log)
        assert was['engine'] == now['engine'] and set(was['cases']) == set(now['cases'])
        for case, row in now['cases'].items():
            old = was['cases'][case]
            maps = {}
            for key, metres in row['map_m'].items():
                pair = [round(v, 2) for v in (old['map_m'][key], metres)], [round(v / 60, 2) for v in (old['segment_ticks'][key], row['segment_ticks'][key])]
                maps[key] = dict(metres=pair[0], seconds=pair[1])
                worst = max(worst[0], abs(pair[0][1] - pair[0][0])), max(worst[1], abs(pair[1][1] - pair[1][0]))
                print(f'{case:<12} {key}  {pair[0][0]:9.2f} → {pair[0][1]:9.2f} m   {pair[1][0]:8.2f} → {pair[1][1]:8.2f} s')
            out[case] = dict(stage=now['stage'], total_m=[round(v, 2) for v in (old['total_m'], row['total_m'])], maps=maps)
    a.out.write_text(json.dumps(dict(order='기준판, 후보', worst_m=round(worst[0], 2), worst_s=round(worst[1], 2), cases=out), ensure_ascii=False, indent=1) + '\n',
                     encoding='utf-8')
    print(f'가장 큰 차이 {worst[0]:.2f} m, {worst[1]:.2f} s')


if __name__ == '__main__':
    main()
