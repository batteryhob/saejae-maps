"""pits.py가 의심한 자리에서 실제로 빠져나올 수 있는지 엔진에서 달리고 뛰어 본다. 비탈을 거슬러 오르는 샛길이 생기지 않았는지도 같은 방법으로 본다.

자리마다 열여섯 방향으로 --seconds 동안 달리며 0.67초마다 뛴다. 끝난 자리가 처음보다 --away 넘게 떨어지면 나온 것으로 친다.
python3 -B tests/rework/escape.py --source COPY --out DIR f:-160.2,-259.2 b:98.8,-167.8
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess

from quick import clone

HERE = Path(__file__).resolve().parent


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, default=HERE.parents[1])
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--away', type=float, default=6)
    p.add_argument('--seconds', type=float, default=7)
    p.add_argument('--each', action='store_true', help='방향마다 끝난 자리와 가장 높이 오른 자리를 적는다')
    p.add_argument('spots', nargs='+', help='맵:x,z')
    a = p.parse_args()
    out = a.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    game = out / 'game'
    if game.exists():
        shutil.rmtree(game)
    clone(a.source.resolve(), game)
    book = {}
    for spot in a.spots:
        key, at = spot.split(':')
        book.setdefault(key, []).append([float(v) for v in at.split(',')])
    tidy = lambda v: [round(n, 1) for n in v]
    for key, at in book.items():
        report = out / f'{key}.json'
        home = out / f'home-{key}'
        shutil.rmtree(home, ignore_errors=True)
        home.mkdir()
        env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data'), XDG_CONFIG_HOME=str(home / 'config'),
                   XDG_CACHE_HOME=str(home / 'cache'), ESCAPE_OUT=str(report),
                   ESCAPE=json.dumps(dict(field=key, at=at, ticks=round(a.seconds * 60))))
        for name in ('DISPLAY', 'WAYLAND_DISPLAY'):
            env.pop(name, None)
        run = subprocess.run(['godot', '--headless', '--fixed-fps', '60', '--path', str(game), '--script', str(HERE / 'escape.gd'),
                              '--', '--stage=' + ('1' if key in 'abc' else '2')],
                             env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1800)
        shutil.rmtree(home)
        if 'ESCAPE_DONE' not in run.stdout:
            print(run.stdout[-2000:])
            raise SystemExit(1)
        for row in json.loads(report.read_text()):
            ways = row['ways']
            gone = [w for w in ways if w['gone'] > a.away]
            best = max(ways, key=lambda w: w['gone'])
            top = max(ways, key=lambda w: w['top'][1])
            print(f"{key} {row['at']}: 선 자리 {tidy(ways[0]['rest'])}, 나온 방향 {len(gone)}/{len(ways)}, "
                  f"가장 멀리 {best['gone']:.1f} m → {tidy(best['end'])}, 가장 높이 {tidy(top['top'])}")
            if a.each:
                for w in ways:
                    print(f"     {w['way']:6.1f}°  끝 {tidy(w['end'])}  꼭대기 {tidy(w['top'])}")
    shutil.rmtree(game)


if __name__ == '__main__':
    main()
