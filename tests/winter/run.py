#!/usr/bin/env python3
"""겨울 맵의 실입력 시험. 봄 시험의 재생기를 그대로 쓰고 명령 넷(winter.gd)만 더한다.
usage: run.py PLAN --stage 5 --partial --out DIR [--source PROJECT] [--common FILE]
--common은 통과한 계획의 way를 그때 누른 입력으로 바꿔 적는다. 나온 파일은 공통 play.py에서 그대로 다시 돈다."""
import importlib.util
import json
from pathlib import Path
import shutil
import sys

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location('play', HERE.parent / 'spring/qa-travel/play.py')
play = importlib.util.module_from_spec(spec)
spec.loader.exec_module(play)
MORE = {'route', 'way', 'stand', 'plunge'}
check, copy = play.validate, play.freeze
last = {}


def validate(plan, stage):
    check({'runs': [dict(run, steps=[dict(c, op='hold') if c.get('op') in MORE else c for c in run['steps']])
                    for run in plan['runs']]}, stage)


def freeze(source, run, plan, pad=False):
    copy(source, run, plan, pad)
    shutil.move(run / 'pad.gd', run / 'pad_base.gd')
    shutil.copyfile(HERE / 'winter.gd', run / 'pad.gd')
    last.update(run=run, plan=plan)
    return play.fingerprint(run)


def common(run, plan):
    runs = []
    for i, phase in enumerate(plan['runs']):
        said = {}
        for line in (run / f'{i:03d}-{phase["start"]}' / 'events.jsonl').read_text(encoding='utf-8').splitlines():
            row = json.loads(line)
            if row['event'] == 'common':
                said.setdefault(row['step'], []).append(row['data'])
        steps = [s for n, c in enumerate(phase['steps']) for s in (said[n] if c['op'] == 'way' else [c])]
        if any(s['op'] in MORE for s in steps):
            raise SystemExit('Only way can be written as shared input.')
        runs.append(dict(phase, steps=steps))
    return dict(runs=runs)


play.validate, play.freeze = validate, freeze
if __name__ == '__main__':
    target = None
    if '--common' in sys.argv:
        at = sys.argv.index('--common')
        target = Path(sys.argv[at + 1])
        del sys.argv[at:at + 2]
    if '--pad' not in sys.argv:
        sys.argv.append('--pad')
    play.main()
    if target:
        target.write_text(json.dumps(common(**last), ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
