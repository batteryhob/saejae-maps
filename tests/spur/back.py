"""떨어진 사람이 들어온 문(EF)으로 되돌아가 E에 서는 추가 시험 두 장. 계획을 적고, 돌리고, 원래 실패한 재생과 견준다.

원래 계획(plans/f-dry-fall-ef.json, plans/f-saddle-fall.json)과 입력기, 판정은 읽기만 한다. 새 계획은 원래 파일의 단계를 그대로 옮기고 이것만 바꾼다.
추락    f-dry-fall-ef만. 목표는 그대로 두고 닿은 것으로 치는 거리를 0.5 m에서 0.7 m로 늘린다. 목표가 벼랑 밑 비탈에 있어 내려선 몸이 0.57 m에서 멈춘다
문      들머리를 문에서 약 15 m 앞까지만 걷고 거기서 portal 단계로 넘는다. 게임의 전환 신호, 도착한 맵과 문, 진행 기록이 모두 맞아야 통과한다(qa-travel/transit.gd)
E       도착한 자리에서 EF 목을 12 m 걸어 조작이 돌아왔는지 본다
자리를 옮겨 놓는 단계는 없다. 입력기는 한 틱에 1 m 넘게 옮겨진 몸을 실패로 본다.

임시 파일, 실행 폴더, 엔진의 사용자 폴더는 모두 ../work/f-grade 아래에 둔다. 엔진은 한 번에 하나만 돈다.

plan     새 계획 두 장을 plans/에 적는다
run      이름을 준 계획을 차례로 돌린다. 원래 계획은 이 판에서도 실패해야 하므로 끝난 값이 0이 아니다
read     두 폴더를 읽어 착지, 되오르기, 돌아온 길, 전환, E에서 걸은 자리를 docs/spur/return에 적는다

python3 -B tests/spur/back.py plan
python3 -B tests/spur/back.py run f-dry-fall-ef f-saddle-fall --out ../work/f-grade/return/base
python3 -B tests/spur/back.py run f-dry-fall-ef-back f-saddle-fall-back --out ../work/f-grade/return/back --shots
python3 -B tests/spur/back.py read --base ../work/f-grade/return/base --back ../work/f-grade/return/back
"""
import argparse
import csv
import hashlib
import json
from math import dist
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import run as shell  # noqa: E402

shell.WORK = shell.ROOT.parent / 'work/f-grade'  # eye.py가 실행 폴더를 정하기 전에 바꾼다
import eye  # noqa: E402
import falls  # noqa: E402

BOOK = shell.ROOT / 'docs/spur/return'
TRIP = 'f>EF>e'
REACH = {'f-dry-fall-ef': 0.7, 'f-saddle-fall': None}  # 원래 계획 → 추락 단계에서 바꿀 거리. None이면 원래 값을 쓴다
GAME = ('main.tscn', 'project.godot', 'maps', 'src', 'fonts', 'art', 'pieces')  # play.copy_project가 옮기는 것
EVERY = 30  # 길의 기록은 이만큼의 틱마다 한 줄이다


def plan():
    for name, reach in REACH.items():
        book = json.loads((HERE / f'plans/{name}.json').read_text(encoding='utf-8'))
        run = book['runs'][0]
        *steps, home, _ = run['steps']  # 마지막 둘은 문 안까지 걷는 들머리와 거기서 찍던 표본이다
        fall = steps[next(n for n, s in enumerate(steps) if s.get('sample', '').endswith('_land')) - 1]
        if reach:
            fall['r'] = reach
        run['steps'] = steps + [
            dict(home, to=0.11), dict(op='hold', ticks=20, sample='back_door'),
            dict(op='portal', id='EF', to='e', eye='ahead'),
            dict(op='hold', ticks=26, sample='back_e', want=dict(map='e', entry='EF', state='ground', portals=[TRIP])),
            dict(op='floor', id='e_f8', **{'from': 0.556, 'to': 0.4}, eye='ahead'),
            dict(op='hold', ticks=20, sample='back_e_walk', want=dict(map='e', floor='e_f8', state='ground'))]
        run['portals'] = [TRIP]
        path = HERE / f'plans/{name}-back.json'
        path.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
        print(path.name, f"{len(run['steps'])}단계. 추락 {fall}")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def made(name):
    """돌린 게임과 계획의 지문"""
    files = sorted(p for part in GAME for p in [shell.ROOT / part, *(shell.ROOT / part).rglob('*')] if p.is_file() and '.godot' not in p.parts)
    game = hashlib.sha256(''.join(f'{p.relative_to(shell.ROOT)} {digest(p)}\n' for p in files).encode()).hexdigest()
    return dict(e=digest(shell.ROOT / 'maps/e_data.gd'), f=digest(shell.ROOT / 'maps/f_data.gd'), game=game, plan=digest(HERE / f'plans/{name}.json'))


def replay(names, out, shots, timeout):
    shell.settle()
    shell.SHARED = tuple(n for n in shell.SHARED if (shell.REWORK / f'{n}.py').is_file())  # 이 사본에는 땅 높이를 읽는 peek.py가 없다
    watch = eye.load()
    watch.flat = lambda *_: []  # 무엇이 보였는지는 재지 않는다. 볼 자리가 없으니 peek.py를 부르는 고도 읽기도 필요 없다
    out.mkdir(parents=True, exist_ok=True)
    eye.pack(out, False)

    def every(display=None):
        codes = []
        for name in names:
            before = made(name)
            codes.append(watch.run(f'spur/{name}', shell.ROOT, dict(see={}, survey=None), out, timeout, display))
            if made(name) != before:
                raise SystemExit(f'돌리는 동안 게임이나 계획이 바뀌었다: {name}')
            (out / f'spur-{name}/made.json').write_text(json.dumps(before, indent=1) + '\n')
        return max(codes)
    if shots:
        with sys.modules['view'].Screen() as display:
            return every(display)
    return every()


def frames(folder):
    with (folder / '000-map/frames.jsonl').open() as file:
        return [json.loads(line) for line in file]


def events(folder, kind):
    """표본 줄은 여정 전체가 들어 있어 길다. 이름이 맞는 줄만 푼다."""
    with (folder / '000-map/events.jsonl').open() as file:
        found = [json.loads(line) for line in file if f'"event":"{kind}"' in line]
    return [e for e in found if e['event'] == kind]


def same(base, back):
    """첫 틱부터 누른 입력과 몸의 자리가 모두 같은 마지막 틱"""
    last = 0
    for a, b in zip(base, back):
        if (a['tick'], a['hold'], a.get('pos')) != (b['tick'], b['hold'], b.get('pos')):
            break
        last = a['tick']
    return last


def leg(rows):
    """걸은 거리, 한 틱에 가장 멀리 옮겨 간 수평 거리, 뜬 틱, 이름 없는 바닥을 디딘 틱"""
    pairs = list(zip(rows, rows[1:]))
    return dict(ticks=rows[-1]['tick'] - rows[0]['tick'], seconds=round((rows[-1]['tick'] - rows[0]['tick']) / 60, 2),
                metres=round(sum(dist(a['pos'], b['pos']) for a, b in pairs), 1),
                longest_step_m=round(max(dist(a['pos'][::2], b['pos'][::2]) for a, b in pairs), 4),
                air_ticks=sum(not r['on_floor'] for r in rows), unnamed_ticks=sum(r['on_floor'] and not r['floor'] for r in rows),
                floors=list(dict.fromkeys(r['floor'] for r in rows if r['on_floor'])))


def stand(row):
    return dict(tick=row['tick'], map=row['map'], at=[round(v, 2) for v in row['pos']], floor=row['floor'], state=row['state'], on_floor=row['on_floor'])


def outcome(folder):
    r = json.loads((folder / '000-map/result.json').read_text())
    return dict(error=r['error'], step=r['step'], ticks=r['ticks'], seconds=round(r['seconds'], 2), metres=round(r['distance_m'], 1), portals=r['portals'])


def track(rows, first, marks, path):
    """추락 1초 전부터 끝까지의 자리. marks의 틱은 건너뛰지 않는다."""
    with path.open('w', newline='') as file:
        sheet = csv.writer(file, lineterminator='\n')
        sheet.writerow(['tick', 'map', 'x', 'y', 'z', 'floor', 'state', 'on_floor', 'step'])
        for r in rows:
            if r['tick'] >= first and 'pos' in r and (r['tick'] % EVERY == 0 or r['tick'] in marks):
                sheet.writerow([r['tick'], r['map'], *(f'{v:.2f}' for v in r['pos']), r['floor'], r['state'], int(r['on_floor']), r['step']])


def read(base, back):
    BOOK.mkdir(parents=True, exist_ok=True)
    book = dict(tools=json.loads((back / 'tools.json').read_text()), same_tools=(back / 'tools.json').read_bytes() == (base / 'tools.json').read_bytes(), runs={})
    for name in REACH:
        old, new = base / f'spur-{name}', back / f'spur-{name}-back'
        was, now = frames(old), frames(new)
        drops = falls.falls(new)
        land, lip = drops[0]['land']['tick'], drops[0]['lip']['tick']
        go, door = events(new, 'travel_started'), None
        row = book['runs'][name] = dict(
            original=dict(plan=f'tests/spur/plans/{name}.json', **outcome(old), end=stand([r for r in was if 'pos' in r][-1]), falls=falls.falls(old)),
            added=dict(plan=f'tests/spur/plans/{name}-back.json', **outcome(new)),
            made=dict(original=json.loads((old / 'made.json').read_text()), added=json.loads((new / 'made.json').read_text())),
            same_until=same(was, now), falls=drops)
        marks = {lip, land}
        if go:
            door = go[0]['tick']
            ready, sample = events(new, 'arrival_ready')[-1], {e['data']['tag']: e['data']['frame'] for e in events(new, 'sample')}
            here = [r for r in now if 'pos' in r and r['map'] == 'e' and r['tick'] >= ready['tick']]
            row['home'] = leg([r for r in now if 'pos' in r and r['map'] == 'f' and drops[0]['rest']['tick'] <= r['tick'] <= door])  # 되오르려고 뛴 틱은 넣지 않는다
            row['crossing'] = dict(
                signal=go[0]['data'], at=stand(next(r for r in now if r['tick'] == door)), transitions=len(go),
                entered=[dict(tick=e['tick'], map=e['data']['map'], entry=e['data']['entry']) for e in events(new, 'map_entered')],
                crossed=[dict(tick=e['tick'], trip=e['data']) for e in events(new, 'crossed')], ready=stand(ready['data']),
                game=[line.strip() for line in (new / '000-map/engine.log').read_text(errors='replace').splitlines() if line.startswith('[map ')],
                taken=events(new, 'map_entered')[-1]['data']['journey']['marks']['taken'])
            if here:
                row['walk'] = dict(**leg(here), end=stand(sample['back_e_walk']) if 'back_e_walk' in sample else stand(here[-1]))
            marks |= {door, ready['tick']}
        track(now, lip - 60, marks, BOOK / f'{name}-back.csv')
        show(name, row, land, lip)
    (BOOK / 'return.json').write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')


def show(name, row, land, lip):
    was, now, drop = row['original'], row['added'], row['falls'][0]
    print(name)
    print(f"  원래 계획: {was['error'] or '통과'} {was['step']}단계 {was['ticks']}틱 {was['end']['at']} {was['end']['floor']}")
    print(f"  추가 계획: {now['error'] or '통과'} {now['step']}단계 {now['ticks']}틱 {now['seconds']} s {now['metres']} m 전환 {now['portals']}")
    print(f"  입력과 자리가 같은 마지막 틱 {row['same_until']}. 떠남 {lip}, 닿음 {land}")
    print(f"  떠남 {drop['lip']['at']} → 닿음 {drop['land']['at']} {drop['land']['floor'] or '이름 없음'} 낙차 {drop['drop_m']} m, 공중 {drop['air_ticks']}틱. 추락 {len(row['falls'])}번")
    if 'back_up' in drop:
        up, rest = drop['back_up'], drop['rest']
        print(f"  되오르기 {up['ticks']}틱 {up['short_m']} m 모자람, 벽에 {'붙음' if up['climbed'] else '붙지 않음'}. 쉼 {rest['at']} {rest['floor'] or '이름 없음'} 마지막 10틱 같은 바닥 {'예' if rest['last10'] else '아니오'}")
    print('  나옴 ' + ', '.join(f"{t['tag']} {t['seconds']} s·{t['metres']} m" for t in drop['later']))
    if 'home' in row:
        home, cross = row['home'], row['crossing']
        print(f"  쉰 자리에서 문까지 {home['seconds']} s {home['metres']} m, 한 틱 최대 {home['longest_step_m']} m, 뜬 틱 {home['air_ticks']}, 이름 없는 바닥 {home['unnamed_ticks']}틱 {home['floors']}")
        print(f"  전환 {cross['signal']} {cross['at']['tick']}틱 {cross['at']['at']} → {cross['ready']} 주운 것 {cross['taken']}")
        print('  ' + ' / '.join(cross['game']))
    if 'walk' in row:
        print(f"  E에서 {row['walk']['metres']} m {row['walk']['floors']} → {row['walk']['end']}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['plan', 'run', 'read'])
    p.add_argument('names', nargs='*')
    p.add_argument('--out', type=Path)
    p.add_argument('--base', type=Path)
    p.add_argument('--back', type=Path)
    p.add_argument('--shots', action='store_true', help='표본마다 게임 화면을 남긴다')
    p.add_argument('--timeout', type=int, default=1800)
    a = p.parse_args()
    if a.what == 'plan':
        plan()
    elif a.what == 'run':
        raise SystemExit(replay(a.names, a.out.resolve(), a.shots, a.timeout))
    else:
        read(a.base.resolve(), a.back.resolve())


if __name__ == '__main__':
    main()
