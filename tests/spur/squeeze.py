"""바위로 막은 물목을 사람이 빠져나가는지 엔진에서 밀어 본다.

자리마다 24방향 × (달리기, 달리며 뛰기, 달리며 구르기)와, 물목 너머를 겨눈 채 좌우로 비비는 시도를 돌린다.
몸이 --line의 왼쪽(첫 점에서 둘째 점을 볼 때)으로 넘어가거나 --floor보다 낮아지면 그 첫 틱을 남기고 실패로 센다. 하나라도 넘으면 끝값이 1이다.

python3 -B tests/spur/run.py tests/spur/squeeze.py --source . --out ../work/spur/squeeze --line -228.5 -331 -228.5 -341 --floor 112 \\
    --goal -232,-334 --goal -231,-336 -221.5,-337 -222.5,-336
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'rework'))
from quick import clone  # noqa: E402

pair = lambda text: [float(v) for v in text.split(',')]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--source', type=Path, default=HERE.parents[1])
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--map', default='f')
    p.add_argument('--line', nargs=4, type=float, required=True, metavar=('X0', 'Z0', 'X1', 'Z1'))
    p.add_argument('--floor', type=float, default=-1e9)
    p.add_argument('--goal', type=pair, action='append', default=[])
    p.add_argument('--ticks', type=int, default=200)
    p.add_argument('--carry', action='store_true', help='돌을 허리에 차고 민다')
    p.add_argument('spots', nargs='+', type=pair, help='x,z')
    argv = [' ' + v if v[:1] == '-' and v[1:2].isdigit() else v for v in sys.argv[1:]]  # 음수 좌표를 옵션으로 읽지 않게 한다
    a = p.parse_args(argv)
    source, out = a.source.resolve(), a.out.resolve()
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    clone(source, out / 'game')
    for path in (HERE.parent / 'spring/qa-ground/segments.gd', HERE / 'squeeze.gd'):
        shutil.copyfile(path, out / path.name)
    job = dict(field=a.map, carry=a.carry, line=a.line, floor=a.floor, goals=a.goal, ticks=a.ticks, spots=a.spots, kinds=['달리기', '뜀', '구르기'])
    home = out / 'home'
    home.mkdir()
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CONFIG_HOME=str(home / 'config'),
               XDG_CACHE_HOME=str(home / 'cache'), JOB=json.dumps(job), REPORT=str(out / 'squeeze.jsonl'))
    for name in ('DISPLAY', 'WAYLAND_DISPLAY'):
        env.pop(name, None)
    run = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(out / 'game'), '--script', str(out / 'squeeze.gd'),
                          '--', '--stage=' + ('1' if a.map in 'abc' else '2')],
                         env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=3600)
    (out / 'squeeze.log').write_text(run.stdout, encoding='utf-8')
    for name in ('home', 'game'):
        shutil.rmtree(out / name)
    if 'SQUEEZE_DONE' not in run.stdout or 'ERROR' in run.stdout:
        print(run.stdout[-3000:])
        raise SystemExit(1)
    rows = [json.loads(line) for line in (out / 'squeeze.jsonl').read_text(encoding='utf-8').splitlines()]
    bad = [r for r in rows if not r['ok']]
    print(f'시도 {len(rows)}, 빠져나간 시도 {len(bad)}, 가장 낮은 발 {min(r["low"] for r in rows):.2f} m, 판정선까지 가장 가까이 간 거리 {-max(r["far"] for r in rows):.2f} m')
    for spot in a.spots:
        mine = [r for r in rows if r['spot'] == spot]
        near = max(mine, key=lambda r: r['far'])
        print(f"  ({spot[0]:g}, {spot[1]:g})  시도 {len(mine)}  빠져나감 {sum(not r['ok'] for r in mine)}  가장 가까이 {-near['far']:.2f} m {near['nearest']} {near['id']} {near['turn']}  "
              f"못 움직이고 끝남 {sum(r['still'] > 60 for r in mine)}")
    for r in bad[:20]:
        print('  빠져나감', r['spot'], r['id'], r['turn'], r['past'])
    raise SystemExit(bool(bad))


if __name__ == '__main__':
    main()
