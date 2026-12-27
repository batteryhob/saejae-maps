"""앞 판에서 만든 저장을 이번 판에서 이어 한다. 첫 실행만 앞 판의 게임으로 돌리고, 이어하기는 이번 판의 게임으로 돌린다.

입력과 판정은 tests/spring/qa-travel 그대로다. 사용자 폴더(저장)는 하나를 함께 쓰고 게임 파일만 바뀐다.
실행마다 저장 파일을 save-N.json으로 남기고, 돌·표시·안개가 이어졌는지 적는다.

python3 -B tests/river/run.py tests/river/older.py d/carry-1 --old ../review/control/game --new . --out DIR
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
TRAVEL = HERE.parent / 'spring/qa-travel'
sys.path.insert(0, str(HERE.parent / 'rework'))
import replay  # noqa: E402

sys.path.insert(0, str(TRAVEL))
import play  # noqa: E402


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def brief(path):
    s = json.loads(path.read_text())
    return dict(map=s['map'], prayer=s['prayer'], marks={k: v for k, v in s['marks'].items() if v}, stones=s['stones'], fog={k: len(v) for k, v in s['fog'].items() if v})


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('plan')
    p.add_argument('--old', type=Path, required=True)
    p.add_argument('--new', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--stage', type=int, default=2)
    p.add_argument('--timeout', type=int, default=1800)
    a = p.parse_args()
    plan = json.loads(replay.find(a.plan).read_text())
    play.validate(plan, a.stage)
    run = a.out.resolve()
    if run.exists():
        raise SystemExit(f'{run}가 이미 있다')
    run.mkdir(parents=True)
    for name, source in (('old', a.old), ('new', a.new)):
        play.copy_project(source.resolve(), run / name)
        print(name, source, 'maps/d_data.gd', digest(run / name / 'maps/d_data.gd')[:12], flush=True)
    for name in ('transit.gd', 'tail_sight.gd', 'spring.gd', 'pad.gd', 'adapter.gd', 'rock_audit.gd'):
        shutil.copyfile(TRAVEL / name, run / name)
    home = run / 'profile'
    (home / 'runtime').mkdir(parents=True, mode=0o700)
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CACHE_HOME=str(home / 'cache'), XDG_CONFIG_HOME=str(home / 'config'),
               XDG_STATE_HOME=str(home / 'state'), XDG_RUNTIME_DIR=str(home / 'runtime'), TMPDIR=str(home))
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY'):
        env.pop(key, None)
    bad, book = 0, []
    for i, phase in enumerate(plan['runs']):
        game = 'new' if i else 'old'
        folder = run / f'{i:03d}-{phase["start"]}'
        folder.mkdir()
        play.dump(folder / 'run.json', dict(phase, fields=play.FIELDS[a.stage], stage=a.stage, first_map=play.FIELDS[a.stage][0], tail=True))
        cmd = ['godot', '--fixed-fps', '60', '--path', str(run / game), '--headless', '--script', str(run / 'pad.gd'), '--', f'--log={folder}', f'--stage={a.stage}']
        if phase['start'] == 'map':
            cmd.append('--entry=' + phase['entry'])
        with (folder / 'engine.log').open('w') as log:
            code = subprocess.run(cmd, env=env, cwd=folder, stdout=log, stderr=subprocess.STDOUT, timeout=a.timeout).returncode
        result = json.loads((folder / 'result.json').read_text())
        broken = 'ERROR' in (folder / 'engine.log').read_text(errors='replace')
        done = code == 0 and not broken and not result['error'] and result['step'] == len(phase['steps']) - 1
        bad += not done
        save = next(home.rglob(f's{a.stage}.json'), None)
        row = dict(phase=i, start=phase['start'], game=game, ok=done, error=result['error'], seconds=round(result['seconds'], 2), metres=round(result['distance_m'], 2),
                   end=[round(v, 2) for v in result.get('last_frame', {}).get('pos', [])], save=brief(save) if save else None)
        if save:
            shutil.copyfile(save, run / f'save-{i}.json')
        book.append(row)
        print('ok  ' if done else 'FAIL', json.dumps(row, ensure_ascii=False), flush=True)
        if not done:
            break
    for name in ('old', 'new', 'profile'):
        shutil.rmtree(run / name)
    (run / 'older.json').write_text(json.dumps(dict(plan=a.plan, old=str(a.old), new=str(a.new), phases=book), ensure_ascii=False, indent=1) + '\n')
    raise SystemExit(bool(bad))


if __name__ == '__main__':
    main()
