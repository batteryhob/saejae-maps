"""바위 둘레와 벼랑 사이의 홈에 몸을 떨어뜨리거나 밀어 넣고 빠져나오는지 엔진에서 본다.

tests/rework/escape.py는 땅의 높이에 몸을 놓아 바위가 있는 자리에서는 바위 속에서 시작한다. 이 도구는 하늘에서 내려 찍은 첫 면에 놓는다.
떨어뜨린 몸이 미끄러져 멈춘 자리만 추려, 자리마다 열여섯 방향으로 --seconds 동안 달리며 0.67초마다 뛴다. --away 넘게 나오면 다음 자리로 넘어가고,
열여섯 방향이 모두 막히면 갇힌 자리로 적는다. --all은 나온 뒤에도 남은 방향을 다 잰다.

--grid X0 Z0 X1 Z1 STEP   이 네모에 일정 간격으로 떨어뜨린다
--push X Z TX TZ          (X, Z)에서 (TX, TZ) 쪽으로 4초 동안 달려 들어간 뒤 나온다

python3 -B tests/ridge/run.py tests/ridge/nook.py --source GAME --map a --out DIR --grid 35 -43 45 -33 1.5 --push 36 -38 41 -38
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


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--source', type=Path, required=True)
    p.add_argument('--map', required=True)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--grid', type=float, nargs=5, action='append', default=[], metavar=('X0', 'Z0', 'X1', 'Z1', 'STEP'))
    p.add_argument('--drop', type=float, nargs=2, action='append', default=[], metavar=('X', 'Z'))
    p.add_argument('--push', type=float, nargs=4, action='append', default=[], metavar=('X', 'Z', 'TX', 'TZ'))
    p.add_argument('--away', type=float, default=6)
    p.add_argument('--seconds', type=float, default=7)
    p.add_argument('--all', action='store_true')
    a = p.parse_args()
    drops = [list(d) for d in a.drop]
    for x0, z0, x1, z1, step in a.grid:
        for n in range(round((z1 - z0) / step) + 1):
            drops += [[round(x0 + k * step, 2), round(z0 + n * step, 2)] for k in range(round((x1 - x0) / step) + 1)]
    out = a.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    game, home, report = out / 'game', out / 'home', out / f'{a.map}.json'
    for folder in (game, home):
        shutil.rmtree(folder, ignore_errors=True)
    clone(a.source.resolve(), game)
    home.mkdir()
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CONFIG_HOME=str(home / 'config'),
               XDG_CACHE_HOME=str(home / 'cache'), NOOK_OUT=str(report),
               NOOK=json.dumps(dict(field=a.map, drops=drops, pushes=a.push, ticks=round(a.seconds * 60), away=a.away, all=a.all)))
    for name in ('DISPLAY', 'WAYLAND_DISPLAY'):
        env.pop(name, None)
    run = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(game), '--script', str(HERE / 'nook.gd'),
                          '--', '--stage=' + ('3' if a.map in 'ghi' else '1' if a.map in 'abc' else '2')],
                         env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=3600)
    shutil.rmtree(home)
    shutil.rmtree(game)
    if 'NOOK_DONE' not in run.stdout:
        print(run.stdout[-3000:])
        raise SystemExit(1)
    stuck = 0
    for row in json.loads(report.read_text()):
        gone = [w for w in row['ways'] if w['gone'] > a.away]
        best = max(row['ways'], key=lambda w: w['gone'])
        stuck += not gone
        print(f"{'갇힘' if not gone else '나옴'} {len(gone):2}/{len(row['ways'])}번 멈춘 자리 {row['rest']} "
              f"가장 멀리 {best['gone']:.1f} m -> {best['end']} {'밀어 넣음 ' + str(row['push']) if row['push'] else '떨어뜨림 ' + str(row['drops'][:4])}")
    print(f'떨어뜨린 {len(drops)}곳, 밀어 넣은 {len(a.push)}번 가운데 갇힌 자리 {stuck}곳')


if __name__ == '__main__':
    main()
