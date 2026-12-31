"""tests/reaudit/space/run.py가 남긴 전후 두 기록에서 표를 뽑는다. 새로 재지 않는다.

python3 -B tests/rework/table.py docs/reaudit/space.json docs/rework/space.json
"""
import json
from pathlib import Path
import sys

NAMES = dict(walkable_m2='추정 보행', off_main_m2='주동선 밖', off_main_gt6_m2='밖 >6 m', core3_m2='3 m 안쪽', core6_m2='6 m 안쪽',
             off_main_core6_m2='밖 >6 m의 너른 자리', off_main_declared_m2='선언한 바닥만 센 밖', floors_m='선형 바닥 길이',
             off_main_floors_m='주동선 밖 바닥 길이', walls='벽', ways='오르는 줄', arenas='전투터', side='곁길')
AREAS = ('walkable_m2', 'off_main_m2', 'off_main_gt6_m2', 'core3_m2', 'core6_m2', 'off_main_core6_m2', 'off_main_declared_m2')
PAIRS = (('a', 'd'), ('b', 'e'), ('c', 'f'))


def value(row, key):
    return row['routes'].get('side', 0) if key == 'side' else row[key]


def sheet(record):
    out = {k: {m: value(v, m) for m in NAMES} for k, v in record['fields'].items()}
    for stage, maps in (('1', 'abc'), ('2', 'def')):
        out[stage] = {m: sum(out[k][m] for k in maps) for m in NAMES}
    return out


def pct(n, d):
    return f'{(n / d - 1) * 100:+.1f} %'.replace('-', '−')


def num(v):
    return f'{v:,.2f}' if isinstance(v, float) and v % 1 else f'{v:,.0f}'


def main():
    before, after = (sheet(json.loads(Path(p).read_text())) for p in sys.argv[1:3])
    print('|맵|' + '|'.join(NAMES[m] for m in AREAS) + '|\n|---|' + '---:|' * len(AREAS))
    for k in ('a', 'b', 'c', '1', 'd', 'e', 'f', '2'):
        for tag, row in (('전', before[k]), ('후', after[k])):
            print(f'|{k.upper()} {tag}|' + '|'.join(num(row[m]) for m in AREAS) + '|')
    for tag, row in (('전', before), ('후', after)):
        print(f'|2/1 {tag}|' + '|'.join(pct(row['2'][m], row['1'][m]) for m in AREAS) + '|')
    print()
    print('|항목|' + '|'.join(f'{b.upper()}/{a.upper()} 전|후' for a, b in PAIRS) + '|2/1 전|후|\n|---|' + '---:|' * 8)
    for m, name in NAMES.items():
        cells = []
        for a, b in (*PAIRS, ('1', '2')):
            cells += [pct(before[b][m], before[a][m]), pct(after[b][m], after[a][m])]
        print(f'|{name}|' + '|'.join(cells) + '|')
    print()
    for a, b in PAIRS:
        left = [f'{NAMES[m]} {num(after[a][m])} → {num(after[b][m])} ({pct(after[b][m], after[a][m])})' for m in NAMES if after[b][m] < after[a][m]]
        print(f'{a.upper()}보다 작은 {b.upper()}:', '; '.join(left) or '없음')
    for k in 'abcdef':
        lost = [f'{NAMES[m]} {num(before[k][m])} → {num(after[k][m])}' for m in NAMES if after[k][m] < before[k][m]]
        print(f'기준보다 줄어든 {k.upper()}:', '; '.join(lost) or '없음')


if __name__ == '__main__':
    main()
