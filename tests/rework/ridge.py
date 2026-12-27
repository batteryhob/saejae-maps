"""A 큰벼루를 오른 뒤를 전후 두 사본에서 같은 입력으로 찍는다. tests/reaudit/cameras의 high-left는 정상에서 끝나 그 다음 길이 남지 않는다.

등반까지는 검수자의 입력 그대로다. 이어서 정상의 곶감을 집고 내려다본 뒤, 기존 high-left와 똑같이 등줄기길을 끝까지 달린다.
게임 카메라는 달리는 방향을 따라 돌지 않으므로 오른쪽 스틱으로 길을 보게 돌린다. 39틱이면 틈 앞의 진행 방향(-67°), 57틱이면 갈림 앞의 진행 방향(75°)이다.
곶감은 같은 명령으로 집지만 놓인 자리가 전후로 다르다. 재생과 촬영, 검증은 tests/reaudit/cameras/run.py가 한다.

python3 -B tests/rework/display.py tests/rework/ridge.py --source COPY --tests tests --out OUT [--before REF]
"""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'reaudit/cameras'))
import run  # noqa: E402
from plans import hold, load, split  # noqa: E402

GAP, END = 0.67, 0.011  # 등줄기길에서 품길이 갈라지는 틈의 앞, 고갯길과 만나는 갈림


def after(tests, _field):
    plan = load(tests, 'high-left')
    climb, ridge = plan['steps'][:7], plan['steps'][7]
    assert climb[-1]['op'] == 'climb' and ridge['id'] == 'a_f15'
    del plan['no_collection']
    fruit = [dict(op='use', id='a_loot4', run=False, r=1.15), hold(18, label='a-gotgam'), hold(16, 'look_down'), hold(16, label='a-gotgam-down'),
             hold(16, 'look_up'), hold(18)]
    along = [hold(39, 'look_right'), split(ridge, ridge['from'], GAP, 'a-ridge-gap'), split(ridge, GAP, 0.11), hold(57, 'look_left'),
             split(ridge, 0.11, END, 'a-ridge-end')]
    return {'ridge': dict(plan, portals=[], steps=climb + fruit + along)}


run.assemble = after
sys.argv += ['--fields', 'a']
raise SystemExit(run.main())
