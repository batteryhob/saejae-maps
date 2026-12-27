"""E와 F의 새 골을 걸은 뒤 지도를 펼친다. 안개가 지나온 길에서만 걷혔는지, 새 땅과 벽이 지도에 그려지는지 본다.

입력은 tests/rework/plans의 계획이고 재생과 촬영, 검증은 tests/reaudit/cameras/run.py가 한다. 안개와 지도에는 쓰지 않는다.

python3 -B tests/rework/display.py tests/rework/atlas.py --source COPY --tests tests --out OUT
"""
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'reaudit/cameras'))
import run  # noqa: E402
from plans import hold  # noqa: E402

# E는 서편 골을 지나 두 번째 전투터까지, F는 바위턱에서 뛰어내린 뒤 안골로 되올라 두 번째 전투터까지 간다
PLANS = dict(e='e-west-walk', f='f-ledge-regain')


def opened(_tests, field):
    plan = json.loads((HERE / f'plans/{PLANS[field]}.json').read_text(encoding='utf-8'))['runs'][0]
    steps = [{k: v for k, v in step.items() if k != 'sample'} for step in plan['steps']]
    return {'valley': dict(plan, steps=steps + [hold(1, 'map'), hold(11, label=f'{field}-valley-atlas'), hold(1, 'map'), hold(14)])}


run.assemble = opened
sys.argv += ['--fields', 'e', 'f']
raise SystemExit(run.main())
