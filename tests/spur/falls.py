"""재생 기록에서 추락과 그 뒤를 읽는다. 엔진을 돌리지 않는다.

걸음을 멈춘 채 몸을 놓지 않은 이어진 입력의 기록(eye.py run의 폴더)만 읽는다. 추락마다 다음을 적는다.
떠난 자리와 바닥, 공중 틱, 내려앉은 자리와 바닥, 낙차
되오르기   plans.py의 press()가 달리기·뛰기·구르기로 벼랑에 붙은 동안 가장 높이 간 발과, 떠난 자리까지 모자란 높이, 그동안 디딘 바닥
쉼         그 뒤 35틱을 손을 떼고 섰을 때 마지막 10틱이 같은 바닥에 닿아 있었는지
나옴       내려앉은 뒤 이름 붙은 자리까지 걸린 시간과 거리

python3 -B tests/spur/falls.py ../work/spur/eye/spur-f-dry-fall-ef [--json OUT]
"""
import argparse
import json
from math import hypot
from pathlib import Path

DROP = 1.5  # 이보다 낮게 내려선 것은 걸음이다


def frames(folder):
    out = []
    with (Path(folder) / '000-map/frames.jsonl').open() as file:
        for line in file:
            row = json.loads(line)
            if 'pos' in row:
                out.append(row)
    return out


def tags(folder):
    """(처음 틱, 끝 틱, 이름). 이름이 붙은 hold만 센다."""
    begun, out = {}, []
    with (Path(folder) / '000-map/events.jsonl').open() as file:
        for line in file:
            if '"event":"begin"' not in line and '"event":"end"' not in line:
                continue  # 표본 줄에는 여정 전체가 들어 있어 길다
            row = json.loads(line)
            if row['event'] == 'begin' and row['data'].get('sample'):
                begun[row['step']] = (row['tick'], row['data']['sample'])
            if row['event'] == 'end' and row['step'] in begun:
                out.append((begun[row['step']][0], row['tick'], begun[row['step']][1]))
    return out


def spot(row):
    return dict(tick=row['tick'], at=[round(v, 2) for v in row['pos']], floor=row['floor'])


def falls(folder):
    rows, names = frames(folder), tags(folder)
    metres = [0.0]
    for a, b in zip(rows, rows[1:]):
        step = hypot(*(q - p for p, q in zip(a['pos'], b['pos'])))
        metres.append(metres[-1] + (step if step < 1 else 0))
    out, k = [], 1
    while k < len(rows):
        if rows[k]['on_floor'] or rows[k]['state'] == 'climb' or not rows[k - 1]['on_floor']:
            k += 1
            continue
        first = k
        while k < len(rows) and not rows[k]['on_floor'] and rows[k]['state'] != 'climb':
            k += 1
        if k == len(rows) or rows[k]['state'] == 'climb' or rows[first - 1]['pos'][1] - rows[k]['pos'][1] < DROP:
            continue
        lip, land = rows[first - 1], rows[k]
        row = dict(lip=spot(lip), air_ticks=k - first, land=spot(land), drop_m=round(lip['pos'][1] - land['pos'][1], 2),
                   thrown_m=round(hypot(land['pos'][0] - lip['pos'][0], land['pos'][2] - lip['pos'][2]), 2))
        after = [t for t in names if t[0] >= land['tick']]
        rest = next((t for t in names if t[2].endswith('_rest') and t[0] > land['tick']), None)
        if rest:
            tried = [r for r in rows if land['tick'] <= r['tick'] <= rest[0]]
            high = max(tried, key=lambda r: r['pos'][1])
            still = [r for r in rows if rest[0] < r['tick'] <= rest[1]]
            row['back_up'] = dict(ticks=len(tried), highest=spot(high), short_m=round(lip['pos'][1] - high['pos'][1], 2),
                                  floors=sorted({r['floor'] for r in tried if r['on_floor']}), climbed=any(r['state'] == 'climb' for r in tried))
            last = still[-10:]
            row['rest'] = dict(ticks=len(still), **spot(still[-1]), last10=all(r['on_floor'] and r['floor'] == last[0]['floor'] for r in last),
                               moved_m=round(hypot(*(q - p for p, q in zip(last[0]['pos'], last[-1]['pos']))), 4))
        order = {r['tick']: n for n, r in enumerate(rows)}
        row['later'] = [dict(tag=t[2], seconds=round((t[0] - land['tick']) / 60, 2), metres=round(metres[order[t[0]]] - metres[k], 1))
                        for t in after if t[0] in order and not any(t[2].endswith(v) for v in ('_face', '_run', '_jump'))]
        before = [t for t in names if t[1] <= lip['tick']]
        row['before'] = [dict(tag=t[2], seconds=round((lip['tick'] - t[0]) / 60, 2)) for t in before if t[0] in order][-14:]
        out.append(row)
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('folders', nargs='+')
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    book = {}
    for folder in a.folders:
        got = book[Path(folder).name] = falls(folder)
        print(Path(folder).name)
        for r in got:
            print(f"  떠남 {r['lip']['at']} {r['lip']['floor']} {r['lip']['tick']}틱 → 공중 {r['air_ticks']}틱 → 닿음 {r['land']['at']} {r['land']['floor']}. 낙차 {r['drop_m']} m, 가로 {r['thrown_m']} m")
            if 'back_up' in r:
                b, s = r['back_up'], r['rest']
                print(f"    되오르기 {b['ticks']}틱: 가장 높이 {b['highest']['at']} ({b['highest']['floor'] or '이름 없음'}), 떠난 자리까지 {b['short_m']} m 모자람. 벽에 붙음 {'있음' if b['climbed'] else '없음'}, 디딘 바닥 {b['floors']}")
                print(f"    쉼 {s['ticks']}틱: {s['at']} {s['floor'] or '이름 없음'}, 마지막 10틱 같은 바닥 {'예' if s['last10'] else '아니오'}, 움직임 {s['moved_m']} m")
            print('    나옴 ' + ', '.join(f"{t['tag']} {t['seconds']} s·{t['metres']} m" for t in r['later']))
    if a.json:
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
