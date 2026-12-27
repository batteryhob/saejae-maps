"""replay.py가 남긴 재생 결과를 한 표로 모은다. 다시 재생하지 않고 기록만 읽는다.

입력마다 걸린 시간, 거리, 등반 상태였던 시간, 전투 외에 돌을 든 거리, 실제로 들어선 전투터를 적는다. 전투터에 들어섰다는 것은
발을 딛고 빈 원 안에 들어왔다는 뜻이다. 적을 만났다는 뜻이 아니다. 문서에 적은 갈림에서 합류까지의 값도 WINDOWS에서 다시 셈한다.

python3 -B tests/rework/collect.py --survey QUICK --replays DIR [DIR ...] --out docs/rework/routes.json
"""
import argparse
import gzip
import json
from math import dist, hypot
from pathlib import Path

CARRY = 'carry'
# 이름표: (입력, 시작, 끝). 이름표의 첫 글자가 맵이다. 정수는 그 단계가 시작된 순간, 좌표 (x, z)는 그 맵에서 그 자리에 가장 가까이 발을 디딘
# 순간, None은 입력을 시작한 순간, CARRY는 돌을 든 첫 틱과 마지막 틱이다
WINDOWS = {
    'A 등줄기길의 틈에서 갈림까지, 품길과 어깨 마당': ('rework/a-hollow-yard', (55.6, -68), (113, -163.6)),
    'A 등줄기길의 틈에서 갈림까지, 등줄기길': ('high-left', (55.6, -68), (113, -163.6)),
    'A 등줄기길의 틈에서 품길로 어깨 마당까지': ('rework/a-hollow-yard', 9, 10),
    'A 어깨 마당에서 장인을 거쳐 마당으로': ('rework/a-hollow-artisan', 16, 22),
    'B 둘째 돌을 기단까지, 벼랑턱·산삼·동쪽 오름': ('rework/b-yard-east', CARRY, CARRY),
    'B 둘째 돌을 기단까지, 벼랑턱·산삼·서편': ('rework/b-yard-west', CARRY, CARRY),
    'C 갈림에서 서쪽 싸움터, 등길과 빠진 이 자리': ('rework/c-gap-yard', 2, 11),
    'C 갈림에서 서쪽 싸움터, 골바닥': ('rework/c-gap-home', 2, 7),
    'C 갈림에서 고개, 등길과 서쪽 싸움터와 덧니벽': ('rework/c-gap-yard', 2, 31),
    'C 관문에서 서쪽 골로 들머리까지': ('rework/c-west-home', 8, 22),
    'D 들머리에서 첫 여울, 물굽이 목과 약초': ('rework/d-neck-ford', None, 8),
    'D 들머리에서 첫 여울, 본길': ('rework/d-fork', None, 2),
    'D 너럭에서 소, 허리벼랑과 허리길': ('rework/d-shelf-left', 4, 29),
    'D 너럭에서 소, 동편 물길': ('d/streams', 7, 11),
    'D 너럭에서 소, 서편 길': ('d/main', 7, 12),
    'E 갈림에서 두 번째 전투터, 서편 골': ('rework/e-west-walk', 2, 8),
    'E 갈림에서 두 번째 전투터, 층층 턱': ('rework/e-tiers-up', 2, 36),
    'E 갈림에서 두 번째 전투터, 본길': ('rework/e-maru-a3', 2, 6),
    'E 윗굽이에서 세 번째 전투터, 마루길': ('rework/e-maru-a3', 19, 25),
    'E 윗굽이에서 기도굴, 마루 벽': ('rework/e-maru-up', 15, 28),
    'E 윗굽이에서 기도굴, 본길': ('e/main', (-42.7, -77.2), 21),
    'E 기도굴에서 세 번째 전투터, 뒤골': ('e/reverse', 3, 5),
    'E 세 번째 전투터에서 기도굴, 터벽과 마루 벽': ('rework/e-a3-up', 6, 32),
    'E 세 번째 전투터에서 기도굴, 뒤골': ('e/walk', 6, 8),
    'F 어귀에서 안골 품까지': ('rework/f-valley-left', 3, 5),
    'F 품에서 골 머리까지': ('rework/f-valley-left', 6, 7),
    'F 어귀에서 고갯목, 안골과 왼쪽 줄': ('rework/f-valley-left', 3, 20),
    'F 어귀에서 고갯목, 안골과 오른쪽 줄': ('rework/f-valley-right', 3, 20),
    'F 어귀에서 고갯목, 돌길': ('f/walk', (-58.3, -5.1), 12),
    'F 어귀에서 첫 터, 안골 품과 서쪽 틈': ('rework/f-slot-out', 3, 8),
    'F 어귀에서 첫 터, 본길': ('f/walk', (-58.3, -5.1), 6),
    'F 첫 터에서 안골 품, 서쪽 틈': ('rework/f-slot-in', 4, 8),
    'F 마른 골의 갈림에서 안부 턱까지': ('rework/f-saddle', 12, 13),
    'F 마른 골의 갈림에서 들머리, 안부와 안골': ('rework/f-saddle', 12, 22),
    'F 마른 골의 갈림에서 들머리, 바위턱': ('rework/f-ledge-drop', (-153, -91.6), 17),
    'F 여우 갈림과 고리의 첫 굽이 사이, 볕골': ('rework/f-sunny-down', (99.6, -132.7), (-36.7, -27.3)),
    'F 여우 갈림과 고리의 첫 굽이 사이, 첫 터': ('f/walk', (-36.7, -27.3), (99.6, -132.7)),
    'F 볕골 어귀에서 첫 터, 약초와 고개': ('rework/f-sunny-up', 6, 24),
    'F 볕골 어귀에서 첫 터, 망바위': ('rework/f-lookout-in', 6, 30),
    'F 턱 끝에서 골 끝으로 돌아서기': ('rework/f-ledge-turn', 14, 15),
    'F 골 끝에서 두 번째 전투터로 되오르기': ('rework/f-ledge-turn', 15, 16),
    'F 떨어진 자리에서 두 번째 전투터, 안골': ('rework/f-ledge-regain', 15, 33),
    'F 두 번째 전투터에서 들머리, 바위턱': ('rework/f-ledge-drop', 10, 17),
}


def places(survey):
    out = {}
    for key in 'abcdef':
        info = json.loads((survey / f'{key}.json').read_text())
        out[key] = [(name, a['pos'], a['clear']) for name, a in info['arenas'].items()]
    return out


def walk(folder, arenas):
    """한 구간의 틱을 차례로 읽는다. track의 한 줄은 (틱, 단계, 거리, 등반 틱, 발을 디뎠나, 위치, 돌을 들었나)다."""
    ticks, climb, metres, last, seen, maps, track = 0, 0, 0.0, None, [], [], []
    with gzip.open(folder / 'frames.jsonl.gz', 'rt') as rows:
        for line in rows:
            f = json.loads(line)
            ticks += 1
            if 'pos' not in f:
                last = None
                continue
            key, (x, y, z) = f['map'], f['pos']
            if key not in maps:
                maps.append(key)
                last = None
            metres += dist(last, f['pos']) if last else 0.0
            last = f['pos']
            climb += f.get('state') == 'climb'
            track.append((f['tick'], f['step'], metres, climb, f['on_floor'], f['pos'], bool(f['carried']), key))
            if not f.get('floor'):
                continue
            for name, at, clear in arenas[key]:
                if name not in seen and hypot(x - at[0], z - at[2]) <= clear and abs(y - at[1]) < 4:
                    seen.append(name)
    return dict(maps=''.join(maps), ticks=ticks, climb_s=round(climb / 60, 1), arenas=seen), track


def moment(track, key, mark, after, late):
    if mark is None:
        return 0, 0.0
    if mark == CARRY:
        held = [i for i, row in enumerate(track) if row[6]]
        return (held[-1] if late else held[0]), 0.0
    if isinstance(mark, int):
        return next(i for i, row in enumerate(track) if row[1] >= mark), 0.0
    gap, i = min((hypot(row[5][0] - mark[0], row[5][2] - mark[1]), i) for i, row in enumerate(track) if i >= after and row[4] and row[7] == key)
    return i, gap


def window(track, key, start, end):
    a, near = moment(track, key, start, 0, False)
    b, far = moment(track, key, end, a, True)
    out = dict(metres=round(track[b][2] - track[a][2], 1), seconds=round((track[b][0] - track[a][0]) / 60, 1),
               climb_s=round((track[b][3] - track[a][3]) / 60, 1))
    if near or far:
        out['off_m'] = round(max(near, far), 2)
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--survey', type=Path, required=True)
    p.add_argument('--replays', type=Path, nargs='+', required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    arenas = places(a.survey)
    rows, count, measured = {}, 0, {}
    for root in a.replays:
        for row in json.loads((root / 'summary.json').read_text()):
            folders = sorted((root / row['name'].replace('/', '-')).glob('20*/[0-9][0-9][0-9]-*'))
            phases = []
            for n, (folder, phase) in enumerate(zip(folders, row['phases'], strict=True)):
                found, track = walk(folder, arenas)
                if phase.get('error'):
                    found['error'] = phase['error']
                phases.append(dict(seconds=phase['seconds'], metres=phase['metres'], carry_m=phase['carry'], **found))
                for title, (name, start, end) in WINDOWS.items():
                    if name == row['name'] and n == 0:
                        measured[title] = dict(input=name, **window(track, title[0].lower(), start, end))
            if row['name'] in rows:
                raise SystemExit(f"{row['name']}가 두 번 나온다")
            rows[row['name']] = dict(ok=row['exit'] == 0, phases=phases)
            count += row['exit'] == 0
    entered = {}
    for name, row in sorted(rows.items()):
        for phase in row['phases']:
            for arena in phase['arenas']:
                entered.setdefault(arena, [])
                if name not in entered[arena]:
                    entered[arena].append(name)
    missing = [n for key in 'abcdef' for n, _, _ in arenas[key] if n not in entered]
    total = dict(inputs=len(rows), completed=count, arenas_entered=dict(sorted(entered.items())), arenas_missed=missing,
                 windows={title: measured[title] for title in WINDOWS if title in measured}, replays=dict(sorted(rows.items())))
    a.out.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(total, ensure_ascii=False, indent=1)
    a.out.write_text(text + '\n', encoding='utf-8')
    for name, row in sorted(rows.items()):
        for phase in row['phases']:
            print('ok  ' if row['ok'] else 'FAIL', name, phase['maps'], phase['seconds'], 's', phase['metres'], 'm climb', phase['climb_s'], 's',
                  ' '.join(phase['arenas']))
    for title in WINDOWS:
        m = measured.get(title)
        print(f'{title}: ' + (f"{m['metres']:,.1f} m {m['seconds']} s 등반 {m['climb_s']} s" + (f" 어긋남 {m['off_m']} m" if 'off_m' in m else '') if m else '없음'))
    print(f'{count}/{len(rows)} completed, arenas never entered: {missing or "none"}')


if __name__ == '__main__':
    main()
