"""tests/river/replay.py처럼 이 폴더의 계획(outlet/이름)을 더한다. 입력기와 판정은 tests/rework/replay.py 그대로다.

python3 -B tests/river/run.py tests/outlet/replay.py "outlet/*" river/d-south river/d-south-jump --out DIR --samples --jobs 1
"""
from pathlib import Path
import sys

TESTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TESTS / 'rework'))
import replay  # noqa: E402

before = replay.find


def find(name):
    head, _, tail = name.rpartition('/')
    return TESTS / head / 'plans' / f'{tail}.json' if head in ('river', 'outlet') else before(name)


replay.find = find

if __name__ == '__main__':
    replay.main()
