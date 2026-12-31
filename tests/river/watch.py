"""입력 계획을 재생하며 게임 카메라가 틱마다 본 것을 적고 간추린다. 입력기는 tests/spring/qa-travel/pad.gd 그대로다(watch.gd).

볼 자리의 목록(watch/*.json)은 묶음마다 [x, y, z]의 목록이다. y가 null이면 조사 격자의 땅에서 lift만큼 올린 자리다.
묶음은 한 자리라도 보이면 보인 것으로 센다. 화면 안이지만 가린 틱과 화면 밖인 틱을 나눠 적는다.

run      계획마다 재생하고 DIR/<이름>/에 watch.jsonl과 재생 기록을 남긴다
read     남긴 기록에서 묶음마다 처음 보인 자리, 보인 시간과 거리, 카메라의 팔 길이를 간추린다

python3 -B tests/river/run.py tests/river/watch.py run river/d-yard d/main --goals tests/river/watch/d.json --survey SURVEY --source . --out DIR
python3 -B tests/river/watch.py read DIR/river-d-yard … --goals tests/river/watch/d.json --json OUT.json
"""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
TRAVEL = HERE.parent / 'spring/qa-travel'
sys.path.insert(0, str(TRAVEL))
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / 'rework'))  # 맨 앞이라 replay는 rework의 것이다
import play  # noqa: E402
import replay  # noqa: E402


def find(name):
    head, _, tail = name.rpartition('/')
    return HERE / 'plans' / f'{tail}.json' if head == 'river' else replay.find(name)


def flat(goals, survey, key):
    """[(묶음, [x, y, z])]"""
    from water import Site
    site = Site(survey, key) if survey else None
    out = []
    for name, row in goals.items():
        for x, y, z in row['at']:
            out.append((name, [x, round(site.height(x, z) + row.get('lift', 0.5), 2) if y is None else y, z]))
    return out


def run(name, source, goals, out, timeout, display=None):
    plan = json.loads(find(name).read_text())
    phase = plan['runs'][0]
    stage = 1 if phase['map'] in 'abc' else 2
    play.validate(dict(runs=[phase]), stage)
    dest = out / name.replace('/', '-')
    if dest.exists():
        shutil.rmtree(dest)
    folder = dest / '000-map'
    folder.mkdir(parents=True)
    play.copy_project(source, dest / 'project')
    play.import_copy(dest / 'project', timeout)
    shutil.copyfile(TRAVEL / 'adapter.gd', dest / 'adapter.gd')
    shutil.copyfile(TRAVEL / 'rock_audit.gd', dest / 'rock_audit.gd')
    points = flat(goals['see'], goals['survey'], phase['map'])
    (dest / 'goals.json').write_text(json.dumps([p for _, p in points]))
    (dest / 'names.json').write_text(json.dumps([n for n, _ in points], ensure_ascii=False))
    play.dump(folder / 'run.json', dict(phase, fields=play.FIELDS[stage], stage=stage, first_map=play.FIELDS[stage][0], tail=False))
    home = dest / 'profile'
    (home / 'runtime').mkdir(mode=0o700, parents=True)
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CACHE_HOME=str(home / 'cache'), XDG_CONFIG_HOME=str(home / 'config'),
               XDG_RUNTIME_DIR=str(home / 'runtime'), TMPDIR=str(home), WATCH=str(dest / 'goals.json'))
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY'):
        env.pop(key, None)
    how = ['--headless']
    if display:  # 화면을 남길 때만 그린다. 그리기는 표본에서만 한다
        env.update(DISPLAY=display, LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='3')
        how = ['--audio-driver', 'Dummy', '--disable-render-loop', '--display-driver', 'x11', '--resolution', '1280x720', '--rendering-method', 'gl_compatibility']
    with (folder / 'engine.log').open('w') as log:
        done = subprocess.run(['godot', '--fixed-fps', '60', '--path', str(dest / 'project'), *how, '--script', str(HERE / 'watch.gd'), '--',
                               f'--log={folder}', f'--stage={stage}', '--entry=' + phase['entry']], env=env, cwd=folder, stdout=log, stderr=subprocess.STDOUT, timeout=timeout)
    shutil.rmtree(dest / 'project')
    shutil.rmtree(home)
    result = json.loads((folder / 'result.json').read_text())
    text = (folder / 'engine.log').read_text(errors='replace')
    print(('ok  ' if done.returncode == 0 and not result['error'] and 'ERROR' not in text else 'FAIL'), name, f"{result['seconds']:.2f} s {result['distance_m']:.2f} m", result['error'], flush=True)
    return done.returncode


def rows(folder):
    """[(틱, 팔, 눈, yaw, pitch, fov, 보임), 몸의 자리, 상태, 여기까지 간 거리]"""
    folder = Path(folder)
    eyes = {}
    for line in (folder / '000-map/watch.jsonl').read_text().splitlines():
        r = json.loads(line)
        eyes[r[0]] = r
    out, last, metres = [], None, 0.0
    for line in (folder / '000-map/frames.jsonl').read_text().splitlines():
        f = json.loads(line)
        if 'pos' not in f or f['tick'] not in eyes:
            continue
        metres += math.dist(last, f['pos']) if last else 0.0
        last = f['pos']
        out.append((eyes[f['tick']], f['pos'], f['state'], metres, f['step']))
    return out


def samples(folder):
    out = []
    for line in (Path(folder) / '000-map/events.jsonl').read_text().splitlines():
        e = json.loads(line)
        if e['event'] == 'sample':
            out.append((e['data']['frame']['tick'], e['data']['tag']))
    return out


def read(folder, only, span=None, near=3.0):
    names = json.loads((Path(folder) / 'names.json').read_text())
    points = json.loads((Path(folder) / 'goals.json').read_text())
    seen = rows(folder)
    if span:
        seen = [r for r in seen if span[0] <= r[0][0] <= span[1]]
    arms = sorted(r[0][1] for r in seen if r[2] == 'ground')
    book = dict(ticks=len(seen), seconds=round(len(seen) / 60, 2), metres=round(seen[-1][3] - seen[0][3], 1),
                arm=dict(least=arms[0], p5=arms[len(arms) // 20], half=arms[len(arms) // 2], close_ticks=sum(a < near for a in arms), ground_ticks=len(arms)) if arms else None, see={})
    for name in dict.fromkeys(names):
        if only and name not in only:
            continue
        mine = [k for k, n in enumerate(names) if n == name]
        runs, run = [], []
        for r in seen:
            if any(r[0][8][k] == 2 for k in mine):
                run.append(r)
            elif run:
                runs.append(run)
                run = []
        runs += [run] if run else []
        first = runs[0][0] if runs else None
        book['see'][name] = dict(
            visible=sum(len(r) for r in runs), hidden=sum(1 for r in seen if not any(r[0][8][k] == 2 for k in mine) and any(r[0][8][k] == 1 for k in mine)),
            first=dict(tick=first[0][0], pos=[round(v, 2) for v in first[1]], metres=round(first[3], 1),
                       far=round(min(math.dist(first[1], points[k]) for k in mine if first[0][8][k] == 2), 1)) if first else None,
            runs=[[r[0][0][0], r[-1][0][0], round(r[-1][3] - r[0][3], 1)] for r in runs if len(r) >= 6])
    return book


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('what', choices=['run', 'read'])
    p.add_argument('names', nargs='+')
    p.add_argument('--goals', type=Path)
    p.add_argument('--survey', type=Path)
    p.add_argument('--source', type=Path, default=HERE.parents[1])
    p.add_argument('--out', type=Path)
    p.add_argument('--shots', action='store_true', help='표본마다 게임 화면을 남긴다')
    p.add_argument('--timeout', type=int, default=1800)
    p.add_argument('--only', nargs='*')
    p.add_argument('--span', type=int, nargs=2)
    p.add_argument('--json', type=Path)
    a = p.parse_args()
    if a.what == 'run':
        goals = dict(see=json.loads(a.goals.read_text()), survey=a.survey)
        a.out.mkdir(parents=True, exist_ok=True)

        def every(display=None):
            return max(run(n, a.source.resolve(), goals, a.out.resolve(), a.timeout, display) for n in a.names)
        if a.shots:
            from view import Screen
            with Screen() as display:
                raise SystemExit(every(display))
        raise SystemExit(every())
    book = {}
    for folder in a.names:
        got = book[Path(folder).name] = read(folder, a.only, a.span)
        arm = got['arm']
        print(f"{Path(folder).name}: {got['seconds']} s {got['metres']} m, 팔 " + (f"가장 짧게 {arm['least']:.2f}, 5% {arm['p5']:.2f}, 가운데 {arm['half']:.2f} m, 3 m보다 짧은 틱 {arm['close_ticks']} / {arm['ground_ticks']}" if arm else '없음'))
        for name, r in got['see'].items():
            if r['first']:
                f = r['first']
                print(f"  {name}: 보임 {r['visible']}틱, 화면 안에서 가림 {r['hidden']}틱. 처음 {f['tick']}틱 ({f['pos'][0]}, {f['pos'][2]}) 여기까지 {f['metres']} m, {f['far']} m 앞. 구간 {r['runs'][:8]}")
            else:
                print(f"  {name}: 보이지 않음. 화면 안에서 가림 {r['hidden']}틱")
    if a.json:
        a.json.write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
