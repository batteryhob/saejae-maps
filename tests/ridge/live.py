"""입력 계획을 그대로 재생하며 표식, 표적이 보인 틱, 게임 화면을 남긴다. 여러 판을 같은 입력으로 돌려 나란히 놓는다.

입력기와 판정은 tests/spring/qa-travel의 pad.gd 그대로이고 live.gd는 보기만 한다. 계획의 단계에 적은 이름에서만 화면을 그린다.
    "view": "이름"                                     단계가 끝난 틱
    "views": [{"label": "이름", "near": [x, z], "r": 0.6}]   단계 도중 그 자리에 처음 든 틱
    "views": [{"label": "이름", "name": "...", "tick": n}]   등반 단계의 정해진 틱
표적은 watch.json에 맵마다 적어 두고 --watch나 계획 맨 위의 "watch"로 더한다. id, 바닥@비율, point:x,y,z이고 |높이를 붙일 수 있다.

python3 -B tests/ridge/run.py tests/ridge/live.py tests/ridge/plans/b-west.json --source 전=GAME --source 후=. --out DIR
"""
import argparse
from contextlib import nullcontext
import gzip
import importlib.util
import json
from math import dist
import os
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
TESTS = HERE.parent
sys.path.insert(0, str(TESTS / 'rework'))
import view  # noqa: E402

spec = importlib.util.spec_from_file_location('travel', TESTS / 'spring/qa-travel/play.py')
play = importlib.util.module_from_spec(spec)
spec.loader.exec_module(play)


def rows(path):
    with gzip.open(path, 'rt') as raw:
        yield from map(json.loads, raw)


def replay(source, plan, watch, out, display):
    """계획의 첫 구간 하나를 돌린다. 결과 폴더에는 기록과 화면만 남긴다."""
    stage = 1 if plan['runs'][0].get('map', 'a') in 'abc' else 2
    bare = dict(runs=plan['runs'][:1])
    play.validate(bare, stage)
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    root = out / 'run'
    root.mkdir()
    play.freeze(source, root, bare, pad=True)
    shutil.copyfile(HERE / 'live.gd', root / 'live.gd')
    shutil.copyfile(TESTS / 'reaudit/cameras/probe.gd', root / 'probe.gd')
    folder, home = root / 'entry', root / 'profile'
    folder.mkdir()
    (home / 'run').mkdir(parents=True, mode=0o700)
    run = bare['runs'][0]
    play.dump(folder / 'run.json', dict(run, fields=play.FIELDS[stage], stage=stage, first_map=play.FIELDS[stage][0], tail=False, watch=watch))
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CACHE_HOME=str(home / 'cache'), XDG_CONFIG_HOME=str(home / 'cfg'),
               XDG_RUNTIME_DIR=str(home / 'run'), XDG_STATE_HOME=str(home / 'state'), TMPDIR=str(home), LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='4')
    for name in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY'):
        env.pop(name, None)
    cmd = ['godot', '--path', str(root / 'project'), '--audio-driver', 'Dummy', '--fixed-fps', '60', '--disable-render-loop']
    if display:
        env['DISPLAY'] = display
        cmd += ['--display-driver', 'x11', '--resolution', '1280x720', '--rendering-method', 'gl_compatibility']
    else:
        cmd += ['--headless']
    cmd += ['--script', str(root / 'live.gd'), '--', f'--log={folder}', f'--stage={stage}']
    if run['start'] == 'map':
        cmd.append('--entry=' + run['entry'])
    with (out / 'engine.log').open('w') as stream:
        done = subprocess.run(cmd, env=env, cwd=folder, stdout=stream, stderr=subprocess.STDOUT, timeout=3600)
    text = (out / 'engine.log').read_text(errors='replace')
    for name in ('events.jsonl', 'frames.jsonl', 'watch.jsonl'):
        if (folder / name).is_file():
            with (folder / name).open('rb') as raw, gzip.open(out / (name + '.gz'), 'wb', compresslevel=2) as packed:
                shutil.copyfileobj(raw, packed)
    for shot in folder.glob('*.png'):
        shutil.move(shot, out / shot.name)
    result = json.loads((folder / 'result.json').read_text()) if (folder / 'result.json').is_file() else dict(error='기록 없음', step=-1)
    shutil.rmtree(root)
    errors = [line for line in text.splitlines() if 'ERROR' in line]
    ok = not done.returncode and not errors and not result['error'] and result['step'] == len(run['steps']) - 1
    return ok, result, errors


def spans(out, watch, field):
    """표적마다 화면 안에 들고 트인 틱의 구간."""
    keys = [w.split('|')[0] for w in watch.get(field, [])]
    seen = {k: [] for k in keys}
    if not (out / 'watch.jsonl.gz').is_file():
        return seen
    for row in rows(out / 'watch.jsonl.gz'):
        if row['m'] != field:
            continue
        for key, code in zip(keys, row['s']):
            if code == '3':
                if seen[key] and seen[key][-1][1] == row['t'] - 1:
                    seen[key][-1][1] = row['t']
                else:
                    seen[key].append([row['t'], row['t']])
    return seen


def summary(out, ok, result, errors, watch):
    events = list(rows(out / 'events.jsonl.gz'))
    at = {}
    metres, last = 0.0, None
    for f in rows(out / 'frames.jsonl.gz'):
        if 'pos' in f:
            metres += dist(last, f['pos']) if last and dist(last, f['pos']) < 5 else 0.0
            last = f['pos']
            at[f['tick']] = (last, metres)
    book = dict(ok=ok, error=result['error'], engine=errors[:5], step=result['step'], ticks=result.get('ticks'), metres=round(result.get('distance_m', 0), 2),
                carry_m=round(result.get('carry_m', 0), 2), pins=[], views=[], watch={})
    for e in events:
        if e['event'] == 'pins' and e['tick']:
            book['pins'].append(dict(tick=e['tick'], map=e['map'], on=e['data']['on'], off=e['data']['off'], pos=[round(v, 2) for v in e['data']['pos']]))
        elif e['event'] == 'view':
            d = e['data']
            book['views'].append(dict(label=d['label'], tick=e['tick'], foot=[round(v, 2) for v in d['actor']], yaw=round(d['yaw_deg'], 1), pitch=round(d['pitch_deg'], 1),
                                      centre_m=round(d['center_median_m'], 1) if d['center_median_m'] else None, pins=sorted(d['pins']),
                                      seen=[k for k, t in d['targets'].items() if t['framed_clear']]))
    for field in watch:
        for key, runs in spans(out, watch, field).items():
            if runs:
                long = max(runs, key=lambda r: r[1] - r[0])
                book['watch'][f'{field}:{key}'] = dict(ticks=sum(r[1] - r[0] + 1 for r in runs), first=runs[0][0], longest=long[1] - long[0] + 1, longest_from=long[0],
                                                       pos=[round(v, 1) for v in at.get(runs[0][0], ([0, 0, 0], 0))[0]], runs=runs[:40])
            else:
                book['watch'][f'{field}:{key}'] = dict(ticks=0)
    return book


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('plans', type=Path, nargs='+')
    p.add_argument('--source', action='append', metavar='이름=폴더', help='기본은 이 사본(후)')
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--watch', nargs='+', default=[], help='맵:표적. 계획에 적은 것에 더한다')
    p.add_argument('--no-shot', action='store_true', help='화면을 그리지 않는다')
    p.add_argument('--sheet', action='store_true', help='같은 이름의 화면을 판마다 나란히 붙인다')
    a = p.parse_args()
    sources = [s.split('=', 1) for s in a.source or ['후=' + str(TESTS.parent)]]
    out, bad = a.out.resolve(), 0
    for file in a.plans:
        plan = json.loads(file.read_text())
        maps = {plan['runs'][0].get('map', 'a')} | {s['to'] for s in plan['runs'][0]['steps'] if s['op'] == 'portal'}
        watch = {k: list(v) for k, v in json.loads((HERE / 'watch.json').read_text()).items() if k in maps}
        for field, keys in plan.get('watch', {}).items():
            watch.setdefault(field, []).extend(k for k in keys if k not in watch[field])
        for text in a.watch:
            field, key = text.split(':', 1)
            watch.setdefault(field, []).append(key)
        found = []
        with nullcontext(None) if a.no_shot else view.Screen() as display:
            for name, source in sources:
                dest = out / file.stem / name
                ok, result, errors = replay(Path(source).resolve(), plan, watch, dest, display)
                book = summary(dest, ok, result, errors, watch)
                (dest / 'summary.json').write_text(json.dumps(book, ensure_ascii=False, indent=1) + '\n')
                bad += not ok
                found.append((name, dest, book))
                print(f"{'ok  ' if ok else 'FAIL'} {file.stem} {name} {book['ticks']}틱 {book['metres']} m 돌 {book['carry_m']} m {book['error']} {errors[:2] or ''}", flush=True)
                for row in book['pins']:
                    print(f"     {row['tick']:6d}틱 {row['map']} {row['pos']} 표식 +{row['on']} -{row['off']}")
                for row in book['views']:
                    print(f"     {row['label']:<20} {row['tick']:6d}틱 발 {row['foot']} yaw {row['yaw']} pitch {row['pitch']} 화면 가운데 {row['centre_m']} m 보임 {row['seen']}")
                for key, row in book['watch'].items():
                    print(f"     {key:<34} {row['ticks']:5d}틱" + (f" 처음 {row['first']}틱 {row['pos']} 가장 길게 {row['longest']}틱({row['longest_from']}부터)" if row['ticks'] else ''))
        if a.sheet and not a.no_shot:
            labels = [v['label'] for v in found[0][2]['views']]
            view.sheet([(f'{name}  {label}', dest / f'{label}.png') for label in labels for name, dest, _ in found], out / file.stem / 'sheet.png')
            print(out / file.stem / 'sheet.png')
    raise SystemExit(1 if bad else 0)


if __name__ == '__main__':
    main()
