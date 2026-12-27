"""F 마른 골의 끝을 tests/reaudit/cameras의 입력 그대로 재생하고 촬영한다.

골의 끝이 옮겨져서, 벼랑 끝으로 다가서는 목표점 하나만 새 턱의 같은 자리(가장자리 앞 1.3 m)로 바꾼다. 나머지 입력, 시점, 판정은 손대지 않는다.
바꾼 값은 첫 줄에 적고, 실제로 쓴 계획은 OUT/f-drop-plan.json에 남는다. 입력이 달라졌으므로 기준과는 자세가 아니라 장면을 견준다.

python3 -B tests/rework/display.py tests/rework/lipcam.py --source COPY --tests tests --out OUT
"""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'reaudit/cameras'))
import run

OLD, NEW = [-67.45, 19.4, 10.75], [-67.8, 19.2, 14.0]
plain = run.assemble


def moved(tests, field):
    case = plain(tests, field)['drop']
    hits = [s for s in case['steps'] if s.get('at') == OLD]
    if len(hits) != 1:
        raise SystemExit(f'목표점이 {len(hits)}개다')
    hits[0]['at'] = NEW
    print('벼랑 끝 목표점', OLD, '->', NEW, flush=True)
    return {'drop': case}


run.assemble = moved
sys.argv += ['--fields', 'f', '--only', 'drop']
raise SystemExit(run.main())
