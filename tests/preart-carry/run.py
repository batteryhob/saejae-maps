#!/usr/bin/env python3
"""공통 재생기의 돌 간격 검사를 같은 입력으로 두 번 돌린다. 게임 그대로는 끝까지 통과하고, 사본의 돌만 한 프레임 늦추면 걸려야 한다.
usage: run.py tests/preart-carry/f-fall-cliff.json --stage 2 --partial --out DIR [--source PROJECT] [--render]"""
import importlib.util
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location('play', HERE.parent / 'spring/qa-travel/play.py')
play = importlib.util.module_from_spec(spec)
spec.loader.exec_module(play)
copy = play.freeze
NOW = '\tvar spot: Transform3D = map.player.carry_point()\n'
LATE = '\tvar spot: Transform3D = get_meta("late", map.player.carry_point())\n\tset_meta("late", map.player.carry_point())\n'
late = []


def freeze(source, run, plan, pad=False):
    copy(source, run, plan, pad)
    stone = run / 'project/src/props/stone.gd'
    text = stone.read_text(encoding='utf-8')
    if text.count(NOW) != 1:
        raise SystemExit('stone.gd가 바뀌어 돌을 한 프레임 늦출 수 없다. NOW와 LATE를 새 코드에 맞춘다.')
    stone.write_text(text.replace(NOW, LATE), encoding='utf-8')
    late.append(run)
    return play.fingerprint(run)


if __name__ == '__main__':
    if '--pad' not in sys.argv:
        sys.argv.append('--pad')
    play.main()
    play.freeze = freeze
    try:
        play.main()
    except SystemExit as stop:
        if not late:
            raise
        error = json.loads((late[0] / 'results.json').read_text(encoding='utf-8'))[-1]['error']
        if not error.startswith('stone detached from actor'):
            raise
        print('한 프레임 늦은 돌이 걸렸다:', error)
    else:
        raise SystemExit('한 프레임 늦은 돌이 통과했다. 돌 간격 검사가 듣지 않는다.')
